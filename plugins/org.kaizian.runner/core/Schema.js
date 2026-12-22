
// General settings of a new install, and the fallback wherever a value is
// missing. Existing settings files never take these over their own values.
var generalDefaults = {
  windowMode: "expanded",
  escapeKeyBehavior: "pop-back-or-close",
  navigationBindings: "emacs",
  rootSearchSensitivity: "medium",
  webSearch: "duckduckgo",
  uiZoom: 1.1,
  animationSpeed: 1
}

var settingsMigrations = [
  {
    version: 1,
    name: "general-settings",
    up: function(doc) {
      doc.general = Object.assign({}, generalDefaults)
      doc.commands = {}
      return doc
    }
  },
  {
    version: 2,
    name: "animation-speed",
    up: function(doc) {
      if (!doc.general || typeof doc.general !== "object") doc.general = {}
      doc.general.animationSpeed = 1
      return doc
    }
  },
  {
    version: 3,
    name: "web-search",
    up: function(doc) {
      if (!doc.general || typeof doc.general !== "object") doc.general = {}
      // A new file has it from version 1. A version 2 file was using Google.
      if (doc.general.webSearch === undefined) doc.general.webSearch = "google"
      return doc
    }
  },
  {
    version: 4,
    name: "drop-unread-settings",
    up: function(doc) {
      // Kept by earlier files, read by nothing: the launcher always opens at the root,
      // on the focused screen, follows the Kaizian theme, and compact mode shows no
      // favorites until you type.
      if (doc.general && typeof doc.general === "object") {
        delete doc.general.showFavoritesInCompactMode
        delete doc.general.windowPresentationMode
        delete doc.general.popToRootTimeout
        delete doc.general.theme
      }
      return doc
    }
  }
]

var frecencyMigrations = [
  {
    version: 1,
    name: "frecency",
    up: function(doc) {
      doc.items = {}
      doc.searchHistory = []
      return doc
    }
  }
]

// Calculator History (SPEC §6.4 calculator_history), capped and pruned by
// Calculator.pushHistory.
var calculatorMigrations = [
  {
    version: 1,
    name: "calculator-history",
    up: function(doc) {
      doc.history = []          // newest first: {id, query, result, copy, kind, createdAt}
      return doc
    }
  }
]

var SEARCH_HISTORY_LIMIT = 20

function pushSearchHistory(history, query) {
  var q = String(query || "").trim()
  var list = Array.isArray(history) ? history.slice() : []
  if (!q) return list
  list = list.filter(function(item) { return item !== q })
  list.unshift(q)
  return list.slice(0, SEARCH_HISTORY_LIMIT)
}

var documents = {
  settings: { file: "settings.json", migrations: settingsMigrations },
  frecency: { file: "frecency.json", migrations: frecencyMigrations },
  calculator: { file: "calculator.json", migrations: calculatorMigrations }
}

var configDefaults = {
  logLevel: "info",
  keepVisibleOnFocusLoss: false,
  // Daily ECB reference rates from frankfurter.dev for currency conversion,
  // the runner's only network request. Off: the launcher stays offline by
  // default, and config.json can turn the rates on.
  currencyRates: false,
  // Superwhisper's glow on the card. It needs a focused toplevel behind the
  // launcher, so it is only used when Superwhisper is installed. [D]
  superwhisperGlow: true,
  // Multiplies list scrolling: touchpad tracking and three rows per wheel
  // notch. [D]
  scrollSpeed: 1,
  // Calculator preferences named after Raycast's (ref 04 App. B) [O].
  remToPxRate: 16,
  workHoursPerDay: 8,
  // "auto" follows the Qt locale; "12h" or "24h" forces a clock. [D]
  clockFormat: "auto"
}

// Values a config key or general setting may take, beyond its type.
var configChoices = {
  clockFormat: ["auto", "12h", "24h"]
}

var generalChoices = {
  windowMode: ["expanded", "compact"],
  escapeKeyBehavior: ["pop-back-or-close", "close-and-pop-to-root"],
  navigationBindings: ["emacs", "vim-motions"],
  rootSearchSensitivity: ["low", "medium", "high"],
  webSearch: ["google", "duckduckgo", "brave", "bing", "startpage", "ecosia"]
}

function validConfigValue(key, value) {
  if (typeof value !== typeof configDefaults[key]) return false
  if (configChoices[key]) return configChoices[key].indexOf(value) >= 0
  if (typeof value === "number") return isFinite(value) && value > 0
  return true
}

function withConfigDefaults(value) {
  var out = {}
  for (var key in configDefaults) out[key] = configDefaults[key]
  if (value && typeof value === "object" && !Array.isArray(value)) {
    for (var k in value) {
      if (configDefaults[k] !== undefined && validConfigValue(k, value[k])) out[k] = value[k]
    }
  }
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    generalDefaults: generalDefaults,
    settingsMigrations: settingsMigrations,
    frecencyMigrations: frecencyMigrations,
    calculatorMigrations: calculatorMigrations,
    pushSearchHistory: pushSearchHistory,
    SEARCH_HISTORY_LIMIT: SEARCH_HISTORY_LIMIT,
    documents: documents,
    configDefaults: configDefaults,
    generalChoices: generalChoices,
    withConfigDefaults: withConfigDefaults
  }
}
