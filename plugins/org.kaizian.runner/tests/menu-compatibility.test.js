const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const vm = require("node:vm")
const { execFileSync } = require("node:child_process")
const KaizianMenu = require("../core/KaizianMenu.js")
const MenuModel = require("../../../base/shell/plugins/menu/MenuModel.js")
const RootSearch = require("../core/RootSearch.js")
const Ranker = require("../core/Ranker.js")
const Frecency = require("../core/Frecency.js")

const deps = { KaizianMenu, Ranker, Frecency }
const backendSource = fs.readFileSync(path.join(__dirname, "../Backend.qml"), "utf8")

function backendFunction(name, params, context) {
  const signature = "function " + name + "(" + params + ")"
  const start = backendSource.indexOf(signature)
  assert.ok(start >= 0, signature)
  const end = backendSource.indexOf("\n  }", start) + 4
  return vm.runInContext("(" + backendSource.slice(start, end) + ")", context)
}

function harness(tree) {
  const summons = []
  const visits = []
  const candidates = RootSearch.menuCandidates(tree, {}, {}, deps)
  const backend = {
    decorated: id => candidates.find(c => c.id === id),
    recordVisit: (id, query) => visits.push({ id, query }),
    summonPlugin: (id, payload) => summons.push({ id, payload: JSON.parse(payload) })
  }
  const context = vm.createContext({ backend, menuSource: { tree }, KaizianMenu, MenuModel })
  backend.openMenu = backendFunction("openMenu", "item", context)
  const perform = backendFunction("performAction", "data", context)
  return { summons, visits, open: id => JSON.parse(JSON.stringify(perform({ id }))) }
}

const shippedMenu = path.join(__dirname, "../../../base/default/kaizian/kaizian-menu.jsonc")

{
  const appearance = "appearance"
  const parsed = { items: MenuModel.parseMenuJsonc(fs.readFileSync(shippedMenu, "utf8")) }
  const tree = KaizianMenu.buildTree(MenuModel, parsed.items, [])

  test("the shipped menu keeps navigation and populates its supported providers", () => {
    for (const id of ["apps", "system", appearance, "setup", "install", "remove", "update"]) {
      assert.ok(tree.children.root.includes(id), id)
    }
    const providers = {}
    for (const item of parsed.items.filter(i => KaizianMenu.PROVIDERS[i.provider])) {
      providers[item.id] = KaizianMenu.providerItems(MenuModel, item.id, item.provider, "First\tfirst\tfirst\nSecond\tsecond\tfirst\n")
    }
    assert.ok(providers[appearance + ".font"])
    assert.ok(providers["update.kernel"])
    const candidates = RootSearch.menuCandidates(tree, {}, providers, deps)
    for (const [id, rows] of Object.entries(providers)) {
      const sections = RootSearch.submenuSections(candidates, id, "", { commands: {}, frecency: {}, nowMs: Date.now() }, deps)
      assert.deepEqual(sections.flatMap(s => s.rows.map(r => r.candidate.id)), rows.map(r => "kaizian:" + r.id))
      assert.equal(candidates.find(c => c.id === "kaizian:" + rows[0].id).checked, true)
      assert.equal(candidates.find(c => c.id === "kaizian:" + rows[1].id).checked, false)
    }
    assert.ok(candidates.some(c => c.title.startsWith("Nightlight")))
  })

  test("the shipped menu's submenus the runner cannot fill open in the Kaizian menu, including links", () => {
    for (const item of parsed.items.filter(i => i.kind === "menu" && i.provider && !KaizianMenu.PROVIDERS[i.provider])) {
      const linked = KaizianMenu.buildTree(MenuModel, parsed.items, MenuModel.parseMenuJsonc(JSON.stringify({ shortcut: { label: "Shortcut", target: item.id } })))
      for (const id of ["kaizian:" + item.id, "kaizian:shortcut"]) {
        const h = harness(linked)
        assert.deepEqual(h.open(id), { close: true })
        assert.deepEqual(h.summons, [{ id: "kaizian.menu", payload: { menu: item.id } }])
        assert.equal(h.visits[0].id, id)
      }
    }
    const h = harness(tree)
    assert.deepEqual(h.open("kaizian:" + appearance), { push: { kind: "menu", menuId: appearance, title: tree.items[appearance].label } })
    assert.deepEqual(h.open("kaizian:" + appearance + ".font"), { push: { kind: "menu", menuId: appearance + ".font", title: tree.items[appearance + ".font"].label } })
    assert.deepEqual(h.summons, [])
  })
}

test("an unknown extension provider opens in the stock menu", () => {
  const tree = KaizianMenu.buildTree(MenuModel, MenuModel.parseMenuJsonc('{"custom":{"label":"Custom","provider":"future-provider"}}'), [])
  const h = harness(tree)
  assert.deepEqual(h.open("kaizian:custom"), { close: true })
  assert.deepEqual(h.summons, [{ id: "kaizian.menu", payload: { menu: "custom" } }])
})

test("kernel rows obey the menu visibility guard and remain searchable when visible", () => {
  const tree = KaizianMenu.buildTree(MenuModel, MenuModel.parseMenuJsonc(fs.readFileSync(shippedMenu, "utf8")), [])
  assert.ok(tree.items["update.kernel"].when)
  const providers = { "update.kernel": KaizianMenu.providerItems(MenuModel, "update.kernel", "kernels", "linux-lts\tlinux-lts\tlinux-lts\n") }
  const visible = RootSearch.menuCandidates(tree, { when: { "update.kernel": true } }, providers, deps)
  assert.ok(visible.some(c => c.id === "kaizian:update.kernel.linux-lts" && c.checked))
  const hidden = RootSearch.menuCandidates(tree, { when: { "update.kernel": false } }, providers, deps)
  assert.ok(!hidden.some(c => c.menuId.startsWith("update.kernel")))
})

test("kernel enumeration reads list/get and set receives the selected value literally", t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "kz-plugins-a."))
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }))
  fs.writeFileSync(path.join(dir, "kaizian-kernel"), '#!/bin/bash\ncase "$1" in\nget) echo linux-lts ;;\nlist) printf "linux\\nlinux-lts\\n" ;;\nset) printf "%s\\0" "$@" ;;\n*) exit 1 ;;\nesac\n', { mode: 0o755 })
  const env = { PATH: dir + ":" + process.env.PATH, HOME: dir, XDG_CONFIG_HOME: dir + "/.config", XDG_DATA_HOME: dir + "/.local/share", XDG_STATE_HOME: dir + "/.local/state", XDG_CACHE_HOME: dir + "/.cache", XDG_RUNTIME_DIR: dir }
  const output = execFileSync("bash", ["-c", KaizianMenu.PROVIDERS.kernels.script], { env, encoding: "utf8" })
  const rows = KaizianMenu.providerItems(MenuModel, "update.kernel", "kernels", output)
  assert.deepEqual(rows.map(r => [r.label, r.isCurrent, r.action]), [["linux", false, "kaizian-kernel set 'linux'"], ["linux-lts", true, "kaizian-kernel set 'linux-lts'"]])
  const value = "it's $(touch " + path.join(dir, "injected") + ") `id`"
  const action = KaizianMenu.PROVIDERS.kernels.actionFor(value)
  assert.equal(execFileSync("bash", ["-c", action], { env, encoding: "utf8" }), "set\0" + value + "\0")
  assert.equal(fs.existsSync(path.join(dir, "injected")), false)
  assert.deepEqual(KaizianMenu.providerItems(MenuModel, "update.kernel", "kernels", ""), [])
})
