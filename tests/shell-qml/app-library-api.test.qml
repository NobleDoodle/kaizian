import QtQuick
import Quickshell
import qs.services

// PluginAppLibraryApi: what a menu or the dock can ask of the shell's apps.
ShellRoot {
  id: root

  property int refreshes: 0

  function check(ok, what) {
    console.log((ok ? "ok - " : "not ok - ") + what)
  }

  PluginAppLibraryApi {
    id: lists
    ownerPluginId: "org.kaizian.dock"
    listsApps: true
    versions: ({ "org.example.App": "1.2.3" })
    _refreshVersions: function() { root.refreshes += 1 }
  }

  PluginAppLibraryApi {
    id: iconsOnly
    ownerPluginId: "org.example.icons"
  }

  Component.onCompleted: {
    check(typeof lists.version === "function" && lists.version({ id: "org.example.App" }) === "1.2.3",
      "a menu or the dock reads an app's version")
    check(lists.version({ id: "org.example.Other" }) === "" && lists.version(null) === "",
      "an app with no known version reads empty")
    if (typeof lists.refreshVersions === "function") lists.refreshVersions()
    check(root.refreshes === 1, "refreshVersions asks the shell")
    check(typeof iconsOnly.refreshVersions !== "function" || (iconsOnly.refreshVersions(), true),
      "a plugin given icons only can call refreshVersions harmlessly")
    console.log("done")
  }
}
