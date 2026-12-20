.pragma library

// The messages between the lock screen service (ExplorerLink.qml, in the
// shell) and the Lockscreen Settings application (ExplorerApp.qml, in its own
// process): one JSON object per line over a Unix socket. Both ends are this
// plugin's, so they change together; VERSION is checked anyway, for an
// application left running across a plugin update. Free of QML so it can be
// tested on its own (tests/explorer-protocol.test.mjs).

var VERSION = 1

// The facade's signals the application acts on, with how many arguments
// each carries. The others are the shell's own: a boot snapshot is taken by
// the shell's explorer, and the open requests travel as `open` messages.
var FORWARDED_SIGNALS = {
  designCustomized: 2,
  designerDesignCreated: 2,
  imagePicked: 1,
  clipDesignAdded: 1,
  bootDesignLoaded: 2
}
var SHELL_SIGNALS = {
  bootResnapshotRequested: 2,
  exploreTabRequested: 1,
  exploreViewRequested: 1
}

// What every QObject has, never part of the facade.
var BUILTINS = {
  objectName: true,
  objectNameChanged: true,
  destroyed: true,
  deleteLater: true,
  destroy: true,
  toString: true
}

// A facade member the application may mirror: a plain identifier, never one
// of the mirror's own (kzMirror...), never a QML keyword.
var KEYWORDS = {
  as: true, break: true, case: true, catch: true, const: true, continue: true, default: true,
  delete: true, do: true, else: true, enum: true, false: true, finally: true, for: true,
  function: true, if: true, import: true, in: true, instanceof: true, let: true, new: true,
  null: true, property: true, readonly: true, required: true, return: true, signal: true,
  switch: true, this: true, throw: true, true: true, try: true, typeof: true, var: true,
  void: true, while: true, with: true, on: true, parent: true, id: true
}

function validName(name) {
  return typeof name === "string" && /^[a-z][A-Za-z0-9_]{0,63}$/.test(name)
    && !BUILTINS[name] && !KEYWORDS[name] && name.indexOf("kzMirror") !== 0
}

function isSignalName(name) {
  return FORWARDED_SIGNALS[name] !== undefined || SHELL_SIGNALS[name] !== undefined
}

// A value as it can travel: JSON's types only. What cannot (a QObject, a
// cycle) travels as null.
function safeValue(value) {
  if (value === undefined || value === null) return null
  var type = typeof value
  if (type === "number") return isFinite(value) ? value : null
  if (type === "string" || type === "boolean") return value
  if (type === "function") return null
  try {
    var text = JSON.stringify(value)
    return text === undefined ? null : JSON.parse(text)
  } catch (_error) {
    return null
  }
}

// The facade's members: its properties, its functions, and the signals the
// application gets. A property's notifier (fooChanged) and the shell's own
// signals are neither.
function describe(api) {
  var out = { props: [], functions: [], signals: {} }
  if (!api) return out
  var keys = []
  for (var key in api) keys.push(key)
  keys.sort()
  for (var i = 0; i < keys.length; i++) {
    var name = keys[i]
    if (!validName(name)) continue
    if (isSignalName(name)) {
      if (FORWARDED_SIGNALS[name] !== undefined) out.signals[name] = FORWARDED_SIGNALS[name]
      continue
    }
    var value
    try { value = api[name] } catch (_error) { continue }
    if (/Changed$/.test(name) && typeof value === "function") {
      var owner = name.slice(0, -7)
      if (owner.length > 0 && keys.indexOf(owner) !== -1) continue
    }
    if (typeof value === "function") out.functions.push(name)
    else out.props.push(name)
  }
  return out
}

function propValues(api, names) {
  var props = {}
  if (!api) return props
  for (var i = 0; i < names.length; i++) {
    var value
    try { value = api[names[i]] } catch (_error) { value = null }
    props[names[i]] = safeValue(value)
  }
  return props
}

// ------------------------------------------------------------ to the app

function helloMessage(api, description, pluginDir) {
  var d = description || describe(api)
  return {
    type: "hello",
    version: VERSION,
    pluginDir: String(pluginDir || ""),
    props: propValues(api, d.props),
    functions: d.functions.slice(),
    signals: JSON.parse(JSON.stringify(d.signals))
  }
}

function stateMessage(api, names) {
  return { type: "state", props: propValues(api, names) }
}

function signalMessage(name, args) {
  var list = []
  var given = args || []
  for (var i = 0; i < given.length; i++) list.push(safeValue(given[i]))
  return { type: "signal", name: String(name), args: list }
}

function replyMessage(id, result) {
  var out = { type: "reply", id: Number(id) || 0, value: result ? safeValue(result.value) : null }
  if (result && result.error) out.error = String(result.error)
  return out
}

// What the window should show: a tab of the explorer (styling, animation,
// seasonal, favorites, boot, settings), the designer, and a design to land on.
var TABS = ["styling", "animation", "seasonal", "favorites", "boot", "settings"]

function cleanRequest(request) {
  var r = request || {}
  var out = {}
  if (typeof r.tab === "string" && TABS.indexOf(r.tab) !== -1) out.tab = r.tab
  if (r.designer === true || r.tab === "designer") out.designer = true
  if (typeof r.select === "string" && /^[A-Za-z0-9_.:-]{1,128}$/.test(r.select)) out.select = r.select
  return out
}

function openMessage(request) {
  return { type: "open", request: cleanRequest(request) }
}

// ------------------------------------------------------------ from the app

function callMessage(id, name, args) {
  var list = []
  var given = args || []
  for (var i = 0; i < given.length; i++) list.push(safeValue(given[i]))
  return { type: "call", id: Number(id) || 0, name: String(name), args: list }
}

// A line from the application, or null when it is not a well-formed call.
function parseIncoming(line) {
  var message
  try { message = JSON.parse(String(line || "")) } catch (_error) { return null }
  if (!message || typeof message !== "object" || message.type !== "call") return null
  if (typeof message.name !== "string" || !validName(message.name)) return null
  if (!Array.isArray(message.args)) message.args = []
  message.id = Number(message.id) || 0
  return message
}

// A call the application asked for: a function of the facade, by name, and
// nothing else.
function callFacade(api, description, name, args) {
  var d = description || describe(api)
  if (!api || !validName(name) || d.functions.indexOf(name) === -1)
    return { value: null, error: "unknown function " + String(name) }
  var list = []
  var given = Array.isArray(args) ? args : []
  for (var i = 0; i < given.length && i < 16; i++) list.push(safeValue(given[i]))
  try {
    return { value: safeValue(api[name].apply(api, list)) }
  } catch (error) {
    return { value: null, error: String(error) }
  }
}

// ------------------------------------------------------------ in the app

// A line from the service, or null when it is not one of its messages.
function parseServerMessage(line) {
  var message
  try { message = JSON.parse(String(line || "")) } catch (_error) { return null }
  if (!message || typeof message !== "object") return null
  switch (message.type) {
  case "hello":
    if (message.version !== VERSION || !message.props || typeof message.props !== "object"
        || !Array.isArray(message.functions) || !message.signals || typeof message.signals !== "object")
      return null
    return message
  case "state":
    return message.props && typeof message.props === "object" ? message : null
  case "signal":
    return validName(message.name) && FORWARDED_SIGNALS[message.name] !== undefined
      && Array.isArray(message.args) ? message : null
  case "reply":
    return message
  case "open":
    message.request = cleanRequest(message.request)
    return message
  }
  return null
}

// The application's stand-in for the facade, as QML: a property for each of
// the facade's, a function for each that sends the call (it answers true at
// once; a false or failed answer comes back as kzMirrorFailed), and the
// forwarded signals. Names that are not plain identifiers are left out, so
// nothing from the socket becomes code.
function mirrorSource(hello) {
  var lines = ["import QtQuick", "QtObject {", "  id: kzMirror",
    "  property var kzMirrorCall: null",
    "  signal kzMirrorFailed(string name, string error)",
    "  function kzMirrorInvoke(name, args) {",
    "    if (typeof kzMirror.kzMirrorCall === \"function\") kzMirror.kzMirrorCall(name, args)",
    "    return true",
    "  }"]
  var props = Object.keys(hello && hello.props ? hello.props : {}).filter(validName).sort()
  var functions = (hello && Array.isArray(hello.functions) ? hello.functions : []).filter(function(name) {
    return validName(name) && props.indexOf(name) === -1 && !isSignalName(name)
  })
  var signals = Object.keys(hello && hello.signals ? hello.signals : {}).filter(function(name) {
    return validName(name) && FORWARDED_SIGNALS[name] !== undefined
  })
  for (var i = 0; i < props.length; i++) lines.push("  property var " + props[i])
  for (var s = 0; s < signals.length; s++) {
    var params = []
    for (var a = 0; a < FORWARDED_SIGNALS[signals[s]]; a++) params.push("var a" + a)
    lines.push("  signal " + signals[s] + "(" + params.join(", ") + ")")
  }
  for (var f = 0; f < functions.length; f++)
    lines.push("  function " + functions[f] + "() { return kzMirror.kzMirrorInvoke(\""
      + functions[f] + "\", Array.prototype.slice.call(arguments)) }")
  lines.push("}")
  return lines.join("\n") + "\n"
}
