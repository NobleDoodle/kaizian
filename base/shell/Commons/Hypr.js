.pragma library

// Hyprland helpers shared by the shell and plugins. A client is either a
// hyprctl clients JSON object or a Quickshell HyprlandToplevel (whose own
// fields come first, then its lastIpcObject).

// Where Kaizian keeps a minimized window (kaizian-window): Hyprland has no
// minimize, so the window waits on this special workspace, tagged with the
// workspace it left.
var MINIMIZED_WORKSPACE = "special:minimized"
var MINIMIZED_FROM_TAG_PREFIX = "kaizian-minimized-from-"

function ipcObject(client) {
  return client && client.lastIpcObject ? client.lastIpcObject : (client || ({}))
}

// "0x…" in lower case, as hyprctl prints it, from a client or a bare address in
// any form (Quickshell's has no prefix); "" for anything that is not hex.
function hexAddress(clientOrAddress) {
  var value = clientOrAddress
  if (value && typeof value === "object")
    value = value.address || ipcObject(value).address
  var raw = String(value || "").trim().replace(/^0x/i, "").toLowerCase()
  return /^[0-9a-f]{1,16}$/.test(raw) ? "0x" + raw : ""
}

function workspaceName(client) {
  var w = client && client.workspace
  if (!(w && typeof w === "object" && w.name !== undefined))
    w = ipcObject(client).workspace
  return String(w && typeof w === "object" ? (w.name || "") : "")
}

function isMinimized(client) {
  return workspaceName(client) === MINIMIZED_WORKSPACE
}

// The workspace id a minimized window left, from its tag, or NaN.
function minimizedFrom(client) {
  var tags = (client && client.tags) || ipcObject(client).tags || []
  for (var i = 0; i < tags.length; i++) {
    var tag = String(tags[i]).replace(/\*$/, "")
    if (tag.indexOf(MINIMIZED_FROM_TAG_PREFIX) === 0)
      return Number(tag.slice(MINIMIZED_FROM_TAG_PREFIX.length))
  }
  return NaN
}
