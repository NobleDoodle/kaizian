import QtQuick
import Quickshell
import qs.services

// PluginRegistry.parseScanOutput: which plugins load and what they are trusted with.
ShellRoot {
  id: root

  function scanEntry(kind, dir, manifest) {
    var text = JSON.stringify(manifest)
    return "===" + kind + "::1::" + dir + "===\n" + text + "\n=== EOM ===\n"
  }

  function manifest(id, kinds, extra) {
    var m = { schemaVersion: 1, id: id, name: id, version: "1.0.0", kinds: kinds, entryPoints: { service: "Service.qml" } }
    for (var k in extra) m[k] = extra[k]
    return m
  }

  function check(ok, what) {
    console.log((ok ? "ok - " : "not ok - ") + what)
  }

  function capabilities(registry, id) {
    var m = registry.installedPlugins[id]
    return m ? JSON.stringify(m.__hostCapabilities || []) : "missing"
  }

  PluginRegistry { id: packaged; firstPartyDir: "/fp"; systemPluginsDir: "/sys"; pluginsDir: "/user" }
  PluginRegistry { id: userCopy; firstPartyDir: "/fp"; systemPluginsDir: "/sys"; pluginsDir: "/user" }
  PluginRegistry { id: clones; firstPartyDir: "/fp"; systemPluginsDir: "/sys"; pluginsDir: "/user" }

  Component.onCompleted: {
    var authenticating = { kaizian: { capabilities: ["authentication", "session-lock"] } }

    packaged.parseScanOutput(scanEntry("system", "/sys/org.kaizian.lockscreen",
      manifest("org.kaizian.lockscreen", ["service"], authenticating)))
    check(capabilities(packaged, "org.kaizian.lockscreen") === '["authentication","session-lock"]',
      "a packaged plugin is trusted with the capabilities it declares")

    userCopy.parseScanOutput(
      scanEntry("system", "/sys/org.kaizian.lockscreen", manifest("org.kaizian.lockscreen", ["service"], authenticating))
      + scanEntry("thirdparty", "/user/org.kaizian.lockscreen", manifest("org.kaizian.lockscreen", ["service"], authenticating)))
    check(userCopy.installedPlugins["org.kaizian.lockscreen"].__sourceDir === "/user/org.kaizian.lockscreen",
      "a user's copy of a packaged plugin takes its place")
    check(capabilities(userCopy, "org.kaizian.lockscreen") === "[]",
      "a user's copy of a packaged plugin is trusted with nothing")

    clones.parseScanOutput(
      scanEntry("firstparty", "/fp/example", manifest("kaizian.example", ["service"], { kaizian: { capabilities: ["authentication"] } }))
      + scanEntry("thirdparty", "/user/com.example.clone", manifest("com.example.clone", ["service"], { kaizian: { clonedFrom: "kaizian.example", capabilities: ["session-lock"] } }))
      + scanEntry("thirdparty", "/user/com.example.compat-clone", manifest("com.example.compat-clone", ["service"], { omarchy: { clonedFrom: "kaizian.example" } }))
      + scanEntry("thirdparty", "/user/kaizian.fake", manifest("kaizian.fake", ["service"], {})))
    check(capabilities(clones, "kaizian.example") === '["authentication"]',
      "a built-in is trusted with the capabilities it declares")
    check(capabilities(clones, "com.example.clone") === '["authentication"]',
      "a third-party clone gets its source's capabilities, not its own")
    check(capabilities(clones, "com.example.compat-clone") === '["authentication"]',
      "a 2F plugin's compatibility metadata counts as its kaizian metadata")
    check(capabilities(clones, "kaizian.fake") === "missing",
      "a third-party kaizian.* id is refused")

    console.log("done")
  }
}
