import QtQuick
import Quickshell
import qs.Commons as Commons
import "designs/Strings.js" as Strings

// The lock screen's text in Kaizian's language (Setup > Region > Language):
// default/i18n/<code>/lockscreen.json, keyed by the English, over the base
// language's catalog (pt for pt-BR). A string no catalog has stays English.
// The service keeps one for the lock screen and its designs, the explorer one
// of its own (it also runs as an application of its own); designs reach it
// as lock.tr("…"), DesignBase.
QtObject {
  id: root

  readonly property string language: Commons.I18n.language
  readonly property string formatLocale: Commons.I18n.formatLocale
  readonly property string baseLanguage: language.split("-")[0]
  // The i18n folder, ending in a slash (a test points it at fixtures).
  property string catalogs: (Quickshell.env("KAIZIAN_PATH") || "/usr/share/kaizian") + "/default/i18n/"

  readonly property var lookup: {
    var merged = ({})
    var layers = [parse(baseFile.text), parse(languageFile.text)]
    for (var i = 0; i < layers.length; i++)
      for (var key in layers[i])
        if (typeof layers[i][key] === "string" && layers[i][key].length > 0) merged[key] = layers[i][key]
    return Strings.makeLookup(merged)
  }

  function tr(text) { return Strings.tr(root.lookup, text) }

  function parse(raw) {
    try {
      var parsed = JSON.parse(raw || "{}")
      return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
    } catch (e) {
      return ({})
    }
  }

  // English is the keys themselves: nothing to read.
  property Commons.WatchedFile baseFile: Commons.WatchedFile {
    path: root.baseLanguage !== root.language && root.baseLanguage !== "en" ? root.catalogs + root.baseLanguage + "/lockscreen.json" : ""
  }
  property Commons.WatchedFile languageFile: Commons.WatchedFile {
    path: root.language !== "en" ? root.catalogs + root.language + "/lockscreen.json" : ""
  }
}
