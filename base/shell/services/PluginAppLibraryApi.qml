import QtQuick

// Detached application-library capability for plugins: icon lookup for every
// plugin, and the app list, launch and removal for menus and the dock
// (listsApps). Callbacks expose those operations without retaining AppLibrary
// or its ShellRoot parent in the plugin-visible object graph.
QtObject {
  required property string ownerPluginId
  property bool listsApps: false

  signal appsChanged()
  signal removalNeedsTerminal()

  property var _entryName: null
  property var _entrySubtext: null
  property var _sortedEntries: null
  property var _iconSource: null
  property var _refreshIcons: null
  property var _launch: null
  property var _refreshVersions: null
  // Each app's package version by desktop id, for menus and the dock (a copy
  // the shell keeps current); version() reads it, so bindings follow it.
  property var versions: ({})
  property var _remove: null

  function entryName(entry) {
    return _entryName ? _entryName(entry) : ""
  }

  function entrySubtext(entry) {
    return _entrySubtext ? _entrySubtext(entry) : ""
  }

  function sortedEntries(query) {
    return _sortedEntries ? _sortedEntries(String(query || "")) : []
  }

  function iconSource(icon) {
    return _iconSource ? _iconSource(icon) : ""
  }

  function refreshIcons() {
    if (_refreshIcons) _refreshIcons()
  }

  function version(entry) {
    return String(versions[String((entry && entry.id) || "")] || "")
  }

  function refreshVersions() {
    if (_refreshVersions) _refreshVersions()
  }

  function launch(desktopId, name) {
    if (_launch) _launch(String(desktopId || ""), String(name || ""))
  }

  function remove(desktopId, name) {
    if (_remove) _remove(String(desktopId || ""), String(name || ""))
  }
}
