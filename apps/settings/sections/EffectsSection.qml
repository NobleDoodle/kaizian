import QtQuick
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
//
// The three things Hyprland draws around and behind windows. Each has a master
// switch, and the settings under it stay visible but inert while it is off —
// they are what the switch turns on, so hiding them would hide the point.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property bool blurOn: app.hyprValue("blur", false) === true
  readonly property bool shadowOn: app.hyprValue("shadow", false) === true
  readonly property bool glowOn: app.hyprValue("glow", false) === true
  // Drawn without a GPU, the session keeps blur and shadows off
  // (default/hypr/software-rendering.lua): a switch there could not turn them on.
  readonly property bool softwareLook: app.hyprValue("software-rendering", false) === true
  readonly property string softwareNote: "Off while this computer draws the screen without a graphics card: it would slow everything down."

  // The menu's Animations On / Off, also under Windows > Animations: it stops
  // Hyprland's motion and the shell's (the menu, msn-ctrl), and leaves blur and
  // shadows to their own switches below.
  Ui.SettingGroup {
    title: "Motion"

    Ui.SwitchRow {
      label: "Animations"
      description: "Windows, workspaces, the menu and the overview move instead of jumping."
      checked: page.app.hyprValue("animations", true) === true
      onRequested: function(next) { page.app.setHypr("animations", next ? "true" : "false") }
      changed: page.app.isChanged("animations")
      onResetRequested: page.app.resetSetting("animations")
    }
  }

  // The same three choices as the menu's Bar Background: one row for the
  // whole look, before the switches that tune the fade itself.
  Ui.SettingGroup {
    title: "Bar background"

    Ui.ChoiceRow {
      label: "Look"
      description: "Transparent drops the bar's background so the wallpaper shows through. Gradient fades it from top to bottom. Solid is one color."
      value: page.app.barState.transparent === true ? "transparent"
           : (page.app.barState.gradient === true && page.app.barState.gradientBar !== false) ? "gradient" : "solid"
      options: [
        { value: "transparent", label: "Transparent" },
        { value: "gradient", label: "Gradient" },
        { value: "solid", label: "Solid" }
      ]
      onPicked: function(next) { page.app.set("bar-look", next) }
      changed: page.app.isChanged("bar-look")
      onResetRequested: page.app.resetSetting("bar-look")
    }
  }

  Ui.SettingGroup {
    title: "Gradient"
    note: "The bar and the dock fade from top to bottom: their background, and their accent border with it. In every style."

    Ui.SwitchRow {
      label: "Enabled"
      description: "For everything below: off, nothing fades."
      checked: page.app.barState.gradient === true
      onRequested: function(next) { page.app.set("bar-gradient", next ? "true" : "false") }
      changed: page.app.isChanged("bar-gradient")
      onResetRequested: page.app.resetSetting("bar-gradient")
    }

    Ui.SwitchRow {
      label: "Bar"
      enabled: page.app.barState.gradient === true
      checked: page.app.barState.gradientBar !== false
      onRequested: function(next) { page.app.set("gradient-bar", next ? "true" : "false") }
      changed: page.app.isChanged("gradient-bar")
      onResetRequested: page.app.resetSetting("gradient-bar")
    }

    Ui.SwitchRow {
      label: "Dock"
      enabled: page.app.barState.gradient === true
      checked: page.app.barState.gradientDock !== false
      onRequested: function(next) { page.app.set("gradient-dock", next ? "true" : "false") }
      changed: page.app.isChanged("gradient-dock")
      onResetRequested: page.app.resetSetting("gradient-dock")
    }

    Ui.SwitchRow {
      label: "Accent tint"
      description: "The top of the fade warmed toward the accent color. Off, it is a lighter shade of the theme background."
      enabled: page.app.barState.gradient === true
      checked: page.app.barState.gradientAccent === true
      onRequested: function(next) { page.app.set("gradient-accent", next ? "true" : "false") }
      changed: page.app.isChanged("gradient-accent")
      onResetRequested: page.app.resetSetting("gradient-accent")
    }

    Ui.SwitchRow {
      label: "Pinned bar"
      description: "Off keeps the bar flat while it is pinned to the screen edge; floating, it still fades."
      enabled: page.app.barState.gradient === true && page.app.barState.gradientBar !== false
      checked: page.app.barState.gradientPinned === true
      onRequested: function(next) { page.app.set("bar-gradient-pinned", next ? "true" : "false") }
      changed: page.app.isChanged("bar-gradient-pinned")
      onResetRequested: page.app.resetSetting("bar-gradient-pinned")
    }
  }

  Ui.SettingGroup {
    title: "Blur"
    note: "Blurs whatever is behind translucent windows and layers. Costs GPU."

    // "Enabled", not the effect's own name: the heading above has already
    // said which effect this is, and a row repeating it read as a second,
    // different Blur.
    Ui.SwitchRow {
      label: "Enabled"
      // Still switchable off when the user's own config turned it on.
      enabled: !page.softwareLook || page.blurOn
      description: page.softwareLook && !page.blurOn ? page.softwareNote : ""
      checked: page.blurOn
      onRequested: function(next) { page.app.setHypr("blur", next ? "true" : "false") }
      changed: page.app.isChanged("blur")
      onResetRequested: page.app.resetSetting("blur")
    }

    Ui.NumberRow {
      label: "Size"
      description: "Blur radius."
      enabled: page.blurOn
      value: page.app.hyprValue("blur-size", 8)
      from: 1
      to: 20
      onCommitted: function(next) { page.app.setHypr("blur-size", next) }
      changed: page.app.isChanged("blur-size")
      onResetRequested: page.app.resetSetting("blur-size")
    }

    Ui.NumberRow {
      label: "Passes"
      description: "More passes is smoother and slower. 3 is a good ceiling."
      enabled: page.blurOn
      value: page.app.hyprValue("blur-passes", 1)
      from: 1
      to: 5
      onCommitted: function(next) { page.app.setHypr("blur-passes", next) }
      changed: page.app.isChanged("blur-passes")
      onResetRequested: page.app.resetSetting("blur-passes")
    }

    Ui.FactorRow {
      label: "Noise"
      description: "Grain mixed into the blur to hide banding."
      enabled: page.blurOn
      minimum: 0
      maximum: 0.2
      value: page.app.hyprValue("blur-noise", 0.02)
      onCommitted: function(next) { page.app.setHypr("blur-noise", next) }
      changed: page.app.isChanged("blur-noise")
      onResetRequested: page.app.resetSetting("blur-noise")
    }

    Ui.FactorRow {
      label: "Contrast"
      enabled: page.blurOn
      minimum: 0
      maximum: 2
      value: page.app.hyprValue("blur-contrast", 1)
      onCommitted: function(next) { page.app.setHypr("blur-contrast", next) }
      changed: page.app.isChanged("blur-contrast")
      onResetRequested: page.app.resetSetting("blur-contrast")
    }

    Ui.FactorRow {
      label: "Brightness"
      enabled: page.blurOn
      minimum: 0
      maximum: 2
      value: page.app.hyprValue("blur-brightness", 1)
      onCommitted: function(next) { page.app.setHypr("blur-brightness", next) }
      changed: page.app.isChanged("blur-brightness")
      onResetRequested: page.app.resetSetting("blur-brightness")
    }

    Ui.PercentRow {
      label: "Vibrancy"
      description: "Saturation boost for the blurred image."
      enabled: page.blurOn
      value: page.app.hyprValue("blur-vibrancy", 0.17)
      onCommitted: function(next) { page.app.setHypr("blur-vibrancy", next) }
      changed: page.app.isChanged("blur-vibrancy")
      onResetRequested: page.app.resetSetting("blur-vibrancy")
    }

    Ui.PercentRow {
      label: "Vibrancy darkness"
      description: "How much vibrancy applies to dark areas."
      enabled: page.blurOn
      value: page.app.hyprValue("blur-vibrancy-darkness", 0)
      onCommitted: function(next) { page.app.setHypr("blur-vibrancy-darkness", next) }
      changed: page.app.isChanged("blur-vibrancy-darkness")
      onResetRequested: page.app.resetSetting("blur-vibrancy-darkness")
    }

    Ui.SwitchRow {
      label: "X-ray"
      description: "Blurs the wallpaper instead of the windows underneath."
      enabled: page.blurOn
      checked: page.app.hyprValue("blur-xray", false) === true
      onRequested: function(next) { page.app.setHypr("blur-xray", next ? "true" : "false") }
      changed: page.app.isChanged("blur-xray")
      onResetRequested: page.app.resetSetting("blur-xray")
    }

    Ui.SwitchRow {
      label: "Special workspace"
      description: "Blurs behind special workspaces."
      enabled: page.blurOn
      checked: page.app.hyprValue("blur-special", false) === true
      onRequested: function(next) { page.app.setHypr("blur-special", next ? "true" : "false") }
      changed: page.app.isChanged("blur-special")
      onResetRequested: page.app.resetSetting("blur-special")
    }

    Ui.SwitchRow {
      label: "Popups"
      description: "Blurs behind menus and tooltips."
      enabled: page.blurOn
      checked: page.app.hyprValue("blur-popups", false) === true
      onRequested: function(next) { page.app.setHypr("blur-popups", next ? "true" : "false") }
      changed: page.app.isChanged("blur-popups")
      onResetRequested: page.app.resetSetting("blur-popups")
    }
  }

  Ui.SettingGroup {
    title: "Shadow"
    note: "Drop shadow cast by windows."

    // "Enabled", not the effect's own name: the heading above has already
    // said which effect this is, and a row repeating it read as a second,
    // different Blur.
    Ui.SwitchRow {
      label: "Enabled"
      // Still switchable off when the user's own config turned it on.
      enabled: !page.softwareLook || page.shadowOn
      description: page.softwareLook && !page.shadowOn ? page.softwareNote : ""
      checked: page.shadowOn
      onRequested: function(next) { page.app.setHypr("shadow", next ? "true" : "false") }
      changed: page.app.isChanged("shadow")
      onResetRequested: page.app.resetSetting("shadow")
    }

    Ui.NumberRow {
      label: "Range"
      description: "How far the shadow reaches."
      suffix: "px"
      enabled: page.shadowOn
      value: page.app.hyprValue("shadow-range", 4)
      from: 0
      to: 50
      onCommitted: function(next) { page.app.setHypr("shadow-range", next) }
      changed: page.app.isChanged("shadow-range")
      onResetRequested: page.app.resetSetting("shadow-range")
    }

    Ui.NumberRow {
      label: "Falloff"
      description: "How sharply the shadow fades out."
      enabled: page.shadowOn
      value: page.app.hyprValue("shadow-render-power", 3)
      from: 1
      to: 4
      onCommitted: function(next) { page.app.setHypr("shadow-render-power", next) }
      changed: page.app.isChanged("shadow-render-power")
      onResetRequested: page.app.resetSetting("shadow-render-power")
    }

    Ui.PercentRow {
      label: "Scale"
      description: "Size of the shadow relative to the window."
      enabled: page.shadowOn
      value: page.app.hyprValue("shadow-scale", 1)
      onCommitted: function(next) { page.app.setHypr("shadow-scale", next) }
      changed: page.app.isChanged("shadow-scale")
      onResetRequested: page.app.resetSetting("shadow-scale")
    }

    Ui.SwitchRow {
      label: "Sharp"
      description: "Hard-edged shadow with no gradient."
      enabled: page.shadowOn
      checked: page.app.hyprValue("shadow-sharp", false) === true
      onRequested: function(next) { page.app.setHypr("shadow-sharp", next ? "true" : "false") }
      changed: page.app.isChanged("shadow-sharp")
      onResetRequested: page.app.resetSetting("shadow-sharp")
    }
  }

  Ui.SettingGroup {
    title: "Glow"
    note: "Halo around the focused window. Its colour is a separate Hyprland option this page leaves alone."

    // "Enabled", not the effect's own name: the heading above has already
    // said which effect this is, and a row repeating it read as a second,
    // different Blur.
    Ui.SwitchRow {
      label: "Enabled"
      checked: page.glowOn
      onRequested: function(next) { page.app.setHypr("glow", next ? "true" : "false") }
      changed: page.app.isChanged("glow")
      onResetRequested: page.app.resetSetting("glow")
    }

    Ui.NumberRow {
      label: "Range"
      description: "How far the glow reaches."
      suffix: "px"
      enabled: page.glowOn
      value: page.app.hyprValue("glow-range", 10)
      from: 0
      to: 50
      onCommitted: function(next) { page.app.setHypr("glow-range", next) }
      changed: page.app.isChanged("glow-range")
      onResetRequested: page.app.resetSetting("glow-range")
    }

    Ui.NumberRow {
      label: "Falloff"
      description: "How sharply the glow fades out."
      enabled: page.glowOn
      value: page.app.hyprValue("glow-render-power", 3)
      from: 1
      to: 4
      onCommitted: function(next) { page.app.setHypr("glow-render-power", next) }
      changed: page.app.isChanged("glow-render-power")
      onResetRequested: page.app.resetSetting("glow-render-power")
    }
  }
}
