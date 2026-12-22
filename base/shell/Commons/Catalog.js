.pragma library

// Kaizian's string catalogs (base/default/i18n/<code>/*.json), as the shell's
// I18n, a plugin's Translations and the menu read them.

// A catalog file's text as an object of strings; {} for anything else.
function parse(raw) {
  try {
    var parsed = JSON.parse(raw || "{}")
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
  } catch (e) {
    return ({})
  }
}

// A key's string (a plural entry's "other" form). The fallback, else the key,
// when the catalogs have none, so a missing string never reads blank.
function lookup(strings, key, fallback) {
  var value = strings ? strings[key] : undefined
  if (value && typeof value === "object") value = value.other
  if (typeof value === "string" && value.length > 0) return value
  return fallback !== undefined ? fallback : key
}

// A language code as ~/.config/kaizian/language holds it ("da", "pt-BR"),
// "en" for anything else.
function languageCode(raw) {
  var code = String(raw || "").trim()
  return /^[a-z]{2,3}(-[A-Za-z]{2})?$/.test(code) ? code : "en"
}
