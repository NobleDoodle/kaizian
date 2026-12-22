import assert from "node:assert/strict"
import { execFile } from "node:child_process"
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { promisify } from "node:util"

const exec = promisify(execFile)
const script = fileURLToPath(new URL("../bin/background-source", import.meta.url))

// Every test drives the real bin/background-source against a throwaway
// sandbox: a fake current-background link, injected through
// KAIZIAN_WORKSPACES_BACKGROUND_LINK, so no real system state is ever read.

// A home and XDG folders inside the sandbox, so nothing outside it is read or made.
const sandboxEnv = (home) => ({
  PATH: "/usr/bin:/bin",
  HOME: home,
  XDG_CONFIG_HOME: join(home, ".config"),
  XDG_DATA_HOME: join(home, ".local/share"),
  XDG_STATE_HOME: join(home, ".local/state"),
  XDG_CACHE_HOME: join(home, ".cache"),
  XDG_RUNTIME_DIR: join(home, "run"),
})

function makeSandbox() {
  const root = mkdtempSync(join(tmpdir(), "kz-workspaces-background-source-"))
  const home = join(root, "home")
  const stateLink = join(root, "state", "background")
  mkdirSync(home)
  mkdirSync(dirname(stateLink))
  const env = { ...sandboxEnv(home), KAIZIAN_WORKSPACES_BACKGROUND_LINK: stateLink }
  return {
    root,
    env,
    addFile(relative) {
      const path = join(root, relative)
      mkdirSync(dirname(path), { recursive: true })
      writeFileSync(path, "fixture\n")
      return path
    },
    linkState(target) {
      rmSync(stateLink, { force: true })
      symlinkSync(target, stateLink)
    },
    source(overrides = {}) {
      return exec(script, [], { env: { ...env, ...overrides } })
    },
  }
}

async function withSandbox(body) {
  const sandbox = makeSandbox()
  try {
    await body(sandbox)
  } finally {
    rmSync(sandbox.root, { recursive: true, force: true })
  }
}

// The contract is exactly one line of compact JSON with a fixed key order.
const assertSingleLine = (stdout) => assert.match(stdout, /^\{[^\r\n]*\}\n$/)

test("resolves the current-background link through every symlink", async () => {
  await withSandbox(async (fx) => {
    const background = fx.addFile("theme/backgrounds/bauhaus.png")
    const intermediate = join(fx.root, "state", "alias")
    symlinkSync(background, intermediate)
    fx.linkState(intermediate) // state/background -> alias -> real file
    const { stdout } = await fx.source()
    assertSingleLine(stdout)
    assert.deepEqual(JSON.parse(stdout), { path: background, kind: "image", source: "state" })
  })
})

test("a video wallpaper is a video when the shell plays its extension", async () => {
  await withSandbox(async (fx) => {
    const cases = [
      ["clip.mp4", "video"],
      ["clip.mkv", "video"],
      ["clip.webm", "video"],
      ["clip.MOV", "video"],
      ["clip.m4v", "video"],
      ["clip.avi", "video"],
      ["clip.wmv", "image"],
      ["photo.png", "image"],
      ["photo.jpeg", "image"],
      ["wallpaper", "image"],
      ["notes.mp4.txt", "image"],
    ]
    for (const [name, kind] of cases) {
      const path = fx.addFile(`wallpapers/${name}`)
      fx.linkState(path)
      const { stdout } = await fx.source()
      assert.deepEqual(JSON.parse(stdout), { path, kind, source: "state" }, name)
    }
  })
})

test("a link to a directory or a relative path reports none", async () => {
  await withSandbox(async (fx) => {
    mkdirSync(join(fx.root, "wallpapers"))
    fx.linkState(join(fx.root, "wallpapers"))
    assert.equal((await fx.source()).stdout, '{"path":"","kind":"none","source":"none"}\n')
    const relative = await fx.source({ KAIZIAN_WORKSPACES_BACKGROUND_LINK: "relative/background" })
    assert.equal(relative.stdout, '{"path":"","kind":"none","source":"none"}\n')
  })
})

test("round-trips paths with spaces, quotes, and backslashes", async () => {
  await withSandbox(async (fx) => {
    const video = fx.addFile("wallpapers/my wall 'paper' \"quoted\" \\slash\\ clip.mp4")
    fx.linkState(video)
    const { stdout } = await fx.source()
    assertSingleLine(stdout)
    assert.equal(JSON.parse(stdout).path, video)
  })
})

test("escapes control characters so the result stays one JSON line", async () => {
  await withSandbox(async (fx) => {
    const background = fx.addFile("state/line\nbreak.png")
    fx.linkState(background)
    const { stdout } = await fx.source()
    assertSingleLine(stdout) // a raw newline would break the one-line shape
    assert.deepEqual(JSON.parse(stdout), { path: background, kind: "image", source: "state" })
  })
})

test("reports none when the state link is broken and no theme copy exists", async () => {
  await withSandbox(async (fx) => {
    fx.linkState(join(fx.root, "state", "gone.png"))
    const { stdout } = await fx.source()
    assert.equal(stdout, '{"path":"","kind":"none","source":"none"}\n')
  })
})

test("a dangling state link falls back to the applied theme's copy of the same file", async () => {
  await withSandbox(async (fx) => {
    fx.linkState(join(fx.root, "themes", "gone", "backgrounds", "wall.jpg"))
    fx.addFile("state/theme/backgrounds/another.jpg")
    const copy = fx.addFile("state/theme/backgrounds/wall.jpg")
    const { stdout } = await fx.source()
    assert.equal(stdout, `{"path":"${copy}","kind":"image","source":"state"}\n`)
  })
})

test("a dangling state link with no same-named copy takes the theme's first image", async () => {
  await withSandbox(async (fx) => {
    fx.linkState(join(fx.root, "themes", "gone", "backgrounds", "wall.jpg"))
    fx.addFile("state/theme/backgrounds/notes.txt")
    fx.addFile("state/theme/backgrounds/b.png")
    const first = fx.addFile("state/theme/backgrounds/a.jpg")
    const { stdout } = await fx.source()
    assert.equal(stdout, `{"path":"${first}","kind":"image","source":"state"}\n`)
  })
})

test("uses the default state link under HOME when KAIZIAN_WORKSPACES_BACKGROUND_LINK is unset", async () => {
  await withSandbox(async (fx) => {
    const background = fx.addFile("home-background.png")
    const defaultLink = join(fx.env.HOME, ".local/state/kaizian/current/background")
    mkdirSync(dirname(defaultLink), { recursive: true })
    symlinkSync(background, defaultLink)
    const { stdout } = await exec(script, [], { env: sandboxEnv(fx.env.HOME) })
    assert.deepEqual(JSON.parse(stdout), { path: background, kind: "image", source: "state" })
  })
})

test("takes no arguments", async () => {
  await withSandbox(async (fx) => {
    await assert.rejects(
      exec(script, ["DP-1"], { env: fx.env }),
      (error) => error.code === 2 && error.stdout === "" && /usage/.test(error.stderr),
    )
  })
})
