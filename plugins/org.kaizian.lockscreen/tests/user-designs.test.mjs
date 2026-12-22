// Designs.js withPartsImport: a design of the user's finds the plugin's shared parts
// wherever the plugin is installed.
//   node --test plugins/org.kaizian.lockscreen/tests/*.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import vm from "node:vm"

const read = name => readFileSync(new URL(`../${name}`, import.meta.url), "utf8")
const designs = {}
vm.createContext(designs)
vm.runInContext(read("Designs.js").replace(/^\.pragma library\s*/m, ""), designs, { filename: "Designs.js" })

const parts = "file:///usr/share/kaizian/plugins/org.kaizian.lockscreen/designs"

test("the template's import, and the ones the service and the designer write, reach the running plugin", () => {
  const template = read("extras/lock-designs/MyDesign.qml")
  const out = designs.withPartsImport(template, parts)
  assert.match(out, /^import "file:\/\/\/usr\/share\/kaizian\/plugins\/org\.kaizian\.lockscreen\/designs"$/m)
  assert.ok(!out.includes("../plugins/"))
  // Everything else in the file stays as it is.
  assert.equal(out.replace(parts, "../plugins/org.kaizian.lockscreen/designs"), template)
  // What DesignStore.qml (customize, clips) and Designer.js (the designer) write.
  for (const source of [read("DesignStore.qml"), read("Designer.js")])
    assert.match(source, /import "\.\.\/plugins\/' \+ (service\.)?pluginId \+ '\/designs"/)
})

test("an older plugin id, an alias and indentation are kept; other imports are not touched", () => {
  const text = [
    "import QtQuick",
    "import \"../plugins/kaizian.lock/designs\" as Parts",
    "  import \"../plugins/org.kaizian.lockscreen/designs\"",
    "import \"../plugins/other.plugin/widgets\"",
    "import \"./local\"",
    "// import \"../plugins/org.kaizian.lockscreen/designs\""
  ].join("\n")
  const out = designs.withPartsImport(text, parts).split("\n")
  assert.equal(out[1], `import "${parts}" as Parts`)
  assert.equal(out[2], `  import "${parts}"`)
  assert.equal(out[3], "import \"../plugins/other.plugin/widgets\"")
  assert.equal(out[4], "import \"./local\"")
  assert.equal(out[5], "// import \"../plugins/org.kaizian.lockscreen/designs\"")
})

test("only a plain file URL is put into the design", () => {
  const text = "import \"../plugins/org.kaizian.lockscreen/designs\"\n"
  for (const bad of ["", "qrc:/designs", "/usr/share/x", "file:///a\"\nimport \"evil", "http://example.com/designs"])
    assert.equal(designs.withPartsImport(text, bad), text, bad)
  assert.equal(designs.withPartsImport(null, parts), "")
})
