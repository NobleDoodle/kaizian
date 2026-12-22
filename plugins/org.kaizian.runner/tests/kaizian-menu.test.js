const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const { execFileSync } = require("node:child_process")
const M = require("../core/KaizianMenu.js")
const repo = path.join(__dirname, "../../..")
const MenuModel = require(path.join(repo, "base/shell/plugins/menu/MenuModel.js"))

const parse = text => MenuModel.parseMenuJsonc(text)
const sample = `{
  // comment line
  "system": {"icon":"x","label":"System","aliases":["power-menu"]},
  "system.lock": {"icon":"l","label":"Lock","action":"kaizian-system-lock"},
  "system.suspend": {"label":"Suspend","when":"false","action":"systemctl suspend"},
  "style": {"label":"Style"},
  "style.font": {"label":"Font","provider":"fonts"},
  "link.to-style": {"label":"Go Style","target":"style"},
  "trigger.clip": {"label":"Clipboard","action":"kaizian-shell shell summon kaizian.clipboard"},
}`

test("the tree infers kinds and parents from the shell's parse", () => {
  const tree = M.buildTree(MenuModel, parse(sample), [])
  assert.equal(tree.items["system"].kind, "menu")
  assert.equal(tree.items["system.lock"].kind, "action")
  assert.equal(tree.items["system.lock"].parent, "system")
  assert.equal(tree.items["link.to-style"].kind, "link")
  assert.deepEqual(tree.items["system"].aliases, ["power-menu"])
})

test("user items override only the fields they set, and append new ids", () => {
  const user = parse(`{"system.lock":{"label":"Lock Screen"},"personal":{"label":"Personal"},"personal.notes":{"label":"Notes","action":"obsidian"}}`)
  const tree = M.buildTree(MenuModel, parse(sample), user)
  assert.equal(tree.items["system.lock"].label, "Lock Screen")
  assert.equal(tree.items["system.lock"].action, "kaizian-system-lock")
  assert.equal(tree.items["system.lock"].icon, "l")
  assert.equal(tree.items["system.lock"].kind, "action")
  assert.deepEqual(tree.children.root, ["system", "style", "link.to-style", "trigger.clip", "personal"])
  assert.deepEqual(tree.children["personal"], ["personal.notes"])
})

test("breadcrumbs and visibility follow the parent chain", () => {
  const tree = M.buildTree(MenuModel, parse(sample), [])
  assert.deepEqual(M.breadcrumb(tree, "system.lock"), ["System"])
  assert.deepEqual(M.breadcrumb(tree, "system"), [])
  const guards = { when: { "system": false }, checked: {}, disabled: {} }
  assert.equal(M.isVisible(tree, guards, "system.lock"), false)
  assert.equal(M.isVisible(tree, { when: {} }, "system.lock"), true)
})

test("the shell's guard script runs in bash and the runner reads its answers", () => {
  const tree = M.buildTree(MenuModel, parse(sample), [])
  const out = execFileSync("bash", ["-c", MenuModel.guardScript(tree.items)], { encoding: "utf8" })
  assert.deepEqual(M.parseGuardOutput(out).when, { "system.suspend": false })
})

test("translated rows take the catalog's label, and keep the English one as a search term", () => {
  const translated = MenuModel.applyTranslations(parse(sample), { "system.lock": { label: "Verrouiller" } })
  const tree = M.buildTree(MenuModel, translated, [])
  assert.equal(tree.items["system.lock"].label, "Verrouiller")
  assert.deepEqual(tree.items["system.lock"].searchTerms, ["Lock"])
})

test("provider output becomes action rows with quoted commands", () => {
  const rows = M.providerItems(MenuModel, "style.font", "fonts", "JetBrains Mono\tJetBrains Mono\tJetBrains Mono\nIt's Font\tIt's Font\tother\n")
  assert.equal(rows.length, 2)
  assert.equal(rows[0].id, "style.font.jetbrains-mono")
  assert.equal(rows[0].isCurrent, true)
  assert.equal(rows[1].action, "kaizian-font-set 'It'\\''s Font'")
  assert.equal(rows[1].parent, "style.font")
})

// The menu Kaizian ships, read by the runner and by the shell's menu: the same rows, in the
// same menus, with the same guards.
test("the shipped menu: the runner has the shell menu's rows and guards", () => {
  const items = parse(fs.readFileSync(path.join(repo, "base/default/kaizian/kaizian-menu.jsonc"), "utf8"))
  assert.ok(items.length > 300, "expected the full menu, got " + items.length)
  const tree = M.buildTree(MenuModel, items, [])
  const shell = MenuModel.mergeMenuSources(items, [])
  assert.deepEqual(tree.order, shell.itemOrder.filter(id => id !== "root"))
  for (const id of tree.order) {
    for (const field of ["parent", "kind", "label", "action", "target", "when", "checked", "disabled", "provider"])
      assert.equal(tree.items[id][field], shell.items[id][field], id + " " + field)
  }
  assert.equal(MenuModel.guardScript(tree.items), MenuModel.guardScript(Object.fromEntries(tree.order.map(id => [id, shell.items[id]]))))
  for (const id of ["apps", "system", "setup", "install", "remove", "update"]) assert.ok(tree.children.root.includes(id), id)
})
