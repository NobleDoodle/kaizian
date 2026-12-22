// The GTK writer in a scratch home: GTK 3 and 4 get the palette in a stylesheet of Theme Sync's
// own, and gtk.css only imports it, below nothing and above the user's own rules.
// gsettings runs on its memory backend and D-Bus points nowhere, so no live setting changes.
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"

const root = new URL("..", import.meta.url).pathname
const PALETTE = {
  background: "#1a1b26", dark_background: "#16161e", darker_background: "#101014",
  lighter_background: "#24283b", foreground: "#c0caf5", dark_foreground: "#a9b1d6",
  light_foreground: "#cfd6f8", bright_foreground: "#ffffff", selection: "#33467c",
  selection_foreground: "#c0caf5", accent: "#7aa2f7", muted: "#565f89", red: "#f7768e",
  bright_red: "#ff7a93", green: "#9ece6a", bright_green: "#b9f27c", yellow: "#e0af68",
  bright_yellow: "#ff9e64", blue: "#7aa2f7", magenta: "#bb9af7", mode: "dark",
}

function scratch() {
  const home = mkdtempSync(join(tmpdir(), "kz-plugins-a."))
  const env = {
    HOME: home,
    XDG_CONFIG_HOME: join(home, ".config"),
    XDG_DATA_HOME: join(home, ".local/share"),
    XDG_STATE_HOME: join(home, ".local/state"),
    XDG_CACHE_HOME: join(home, ".cache"),
    XDG_RUNTIME_DIR: join(home, "run"),
    GSETTINGS_BACKEND: "memory",
    DBUS_SESSION_BUS_ADDRESS: "unix:path=/nonexistent",
    KAIZIAN_THEME_SYNC_PALETTE_TSV: Object.entries(PALETTE).map(([k, v]) => `${k}\t${v}`).join("\n"),
  }
  mkdirSync(env.XDG_RUNTIME_DIR, { mode: 0o700 })
  return { home, env }
}

const sync = env => spawnSync(join(root, "lib/sync-gtk-theme"), [], { env, encoding: "utf8" })

test("GTK 3 and 4 get the palette, and gtk.css keeps the user's rules below the import", () => {
  const { home, env } = scratch()
  try {
    mkdirSync(join(home, ".config/gtk-3.0"), { recursive: true })
    writeFileSync(join(home, ".config/gtk-3.0/gtk.css"), "window { padding: 1px; }\n")
    const run = sync(env)
    assert.equal(run.status, 0, run.stderr)
    for (const version of ["gtk-3.0", "gtk-4.0"]) {
      const dir = join(home, ".config", version)
      const css = readFileSync(join(dir, "kaizian-theme-sync.css"), "utf8")
      assert.match(css, /@define-color accent_bg_color #7aa2f7;/)
      assert.match(css, /#1a1b26/)
      const gtk = readFileSync(join(dir, "gtk.css"), "utf8")
      assert.equal(gtk.split("\n")[0], '@import url("kaizian-theme-sync.css");')
      assert.ok(readdirSync(dir).every(name => !name.endsWith(".tmp")), "no temporaries left")
    }
    assert.match(readFileSync(join(home, ".config/gtk-3.0/gtk.css"), "utf8"), /window \{ padding: 1px; \}/)
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
})

test("a second run with the same palette rewrites nothing", () => {
  const { home, env } = scratch()
  try {
    assert.equal(sync(env).status, 0)
    const css = join(home, ".config/gtk-4.0/kaizian-theme-sync.css")
    const before = spawnSync("stat", ["-c", "%i %Y", css], { encoding: "utf8" }).stdout
    assert.equal(sync(env).status, 0)
    assert.equal(spawnSync("stat", ["-c", "%i %Y", css], { encoding: "utf8" }).stdout, before)
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
})

test("a color that is not #rrggbb stops the writer before anything is written", () => {
  const { home, env } = scratch()
  try {
    env.KAIZIAN_THEME_SYNC_PALETTE_TSV = env.KAIZIAN_THEME_SYNC_PALETTE_TSV.replace("#7aa2f7", "red;}*{x")
    const run = sync(env)
    assert.notEqual(run.status, 0)
    assert.match(run.stderr, /invalid palette color/)
    assert.throws(() => readFileSync(join(home, ".config/gtk-3.0/kaizian-theme-sync.css")))
  } finally {
    rmSync(home, { recursive: true, force: true })
  }
})
