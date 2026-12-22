// Opt-in workaround for HDMI drivers that fail after locked display sleep.
// entry is the plugin's own settings entry.
function keepDisplaysOn(entry, screens) {
  if (!entry || entry.keepDisplaysOnWithHdmi !== true) return false
  for (var j = 0; screens && j < screens.length; j++) {
    var screen = screens[j]
    if (screen && /^HDMI-A-[0-9]+$/.test(String(screen.name || ""))) return true
  }
  return false
}

if (typeof module !== "undefined") module.exports = { keepDisplaysOn: keepDisplaysOn }
