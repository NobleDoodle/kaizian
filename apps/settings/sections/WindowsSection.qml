import QtQuick
import qs.Commons
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
Ui.SectionBody {
  id: page
  property var app: null
  readonly property bool titleBars: page.app.hyprValue("title-bars-installed", false) === true
  Ui.SettingGroup {
    title: "Gaps and borders"

    Ui.NumberRow {
      label: "Inner gaps"
      suffix: "px"
      value: page.app.hyprValue("gaps-in", 0)
      from: 0
      to: 40
      onCommitted: function(next) { page.app.setHypr("gaps-in", next) }
      changed: page.app.isChanged("gaps-in")
      onResetRequested: page.app.resetSetting("gaps-in")
    }

    Ui.NumberRow {
      label: "Outer gaps"
      suffix: "px"
      value: page.app.hyprValue("gaps-out", 0)
      from: 0
      to: 60
      onCommitted: function(next) { page.app.setHypr("gaps-out", next) }
      changed: page.app.isChanged("gaps-out")
      onResetRequested: page.app.resetSetting("gaps-out")
    }

    Ui.NumberRow {
      label: "Border width"
      suffix: "px"
      value: page.app.hyprValue("border-size", 0)
      from: 0
      to: 10
      onCommitted: function(next) { page.app.setHypr("border-size", next) }
      changed: page.app.isChanged("border-size")
      onResetRequested: page.app.resetSetting("border-size")
    }

    Ui.NumberRow {
      label: "Floating gaps"
      description: "Gap around floating windows. 0 follows the inner gap."
      suffix: "px"
      value: page.app.hyprValue("float-gaps", 0)
      from: 0
      to: 40
      onCommitted: function(next) { page.app.setHypr("float-gaps", next) }
      changed: page.app.isChanged("float-gaps")
      onResetRequested: page.app.resetSetting("float-gaps")
    }

    Ui.NumberRow {
      label: "Workspace gaps"
      description: "Extra space between workspaces while they slide past."
      suffix: "px"
      value: page.app.hyprValue("gaps-workspaces", 0)
      from: 0
      to: 100
      onCommitted: function(next) { page.app.setHypr("gaps-workspaces", next) }
      changed: page.app.isChanged("gaps-workspaces")
      onResetRequested: page.app.resetSetting("gaps-workspaces")
    }

    Ui.SwitchRow {
      label: "Border inside window"
      description: "Counts the border as part of the window rather than drawing it outside."
      checked: page.app.hyprValue("border-part-of-window", true) === true
      onRequested: function(next) { page.app.setHypr("border-part-of-window", next ? "true" : "false") }
      changed: page.app.isChanged("border-part-of-window")
      onResetRequested: page.app.resetSetting("border-part-of-window")
    }

    Ui.NumberRow {
      label: "Corner rounding"
      suffix: "px"
      value: page.app.hyprValue("rounding", 0)
      from: 0
      to: 30
      onCommitted: function(next) { page.app.setHypr("rounding", next) }
      changed: page.app.isChanged("rounding")
      onResetRequested: page.app.resetSetting("rounding")
    }

    Ui.FactorRow {
      label: "Roundness curve"
      description: "2.0 is a circle; higher gets you a squircle."
      minimum: 1
      maximum: 10
      value: page.app.hyprValue("rounding-power", 2)
      onCommitted: function(next) { page.app.setHypr("rounding-power", next) }
      changed: page.app.isChanged("rounding-power")
      onResetRequested: page.app.resetSetting("rounding-power")
    }
  }

  Ui.SettingGroup {
    id: titleBarGroup
    title: "Title bars"
    readonly property bool on: page.titleBars && page.app.hyprValue("title-bars", "floating") !== "never"
    readonly property bool canMinimize: page.app.hyprValue("title-bar-can-minimize", false) === true
    // Turning Close off asks first: without it a window closes only with Super + W or its
    // own menu. The switch stays on until the notice below is answered.
    property bool askCloseOff: false

    Ui.ChoiceRow {
      label: "Show title bars"
      description: page.titleBars
        ? "A bar with the window's name to drag it by, and buttons to close, maximize and minimize it."
        : "Install the kaizian-hyprbars package to use title bars."
      enabled: page.titleBars
      value: String(page.app.hyprValue("title-bars", "floating"))
      options: [
        { value: "floating", label: "Floating" },
        { value: "always", label: "Always" },
        { value: "never", label: "Never" }
      ]
      onPicked: function(next) { page.app.setHypr("title-bars", next) }
      changed: page.app.isChanged("title-bars")
      onResetRequested: page.app.resetSetting("title-bars")
    }

    Ui.TitleBarPreview {
      visible: titleBarGroup.on
      corner: String(page.app.hyprValue("title-bar-buttons", "right"))
      buttonStyle: String(page.app.hyprValue("title-bar-style", "kaizian"))
      circleColors: String(page.app.hyprValue("title-bar-circle-colors", "theme"))
      titleAlign: String(page.app.hyprValue("title-bar-title-align", "center"))
      barHeight: Number(page.app.hyprValue("title-bar-height", 30))
      showClose: page.app.hyprValue("title-bar-close", true) === true
      showMinimize: page.app.hyprValue("title-bar-minimize", true) === true && titleBarGroup.canMinimize
      showMaximize: page.app.hyprValue("title-bar-maximize", true) === true
      showTile: page.app.hyprValue("title-bar-tile", false) === true
      colors: page.app.hyprValue("title-bar-colors", ({}))
    }

    Ui.ChoiceRow {
      label: "Button style"
      description: {
        var style = String(page.app.hyprValue("title-bar-style", "kaizian"))
        if (style === "circles") return "Small circles, as on macOS. Their symbols show when you point at them."
        if (style === "gnome") return "Round buttons with a light fill and their symbols always shown, as on GNOME."
        return "Kaizian's own: the symbols alone, sized to the bar."
      }
      enabled: titleBarGroup.on
      value: String(page.app.hyprValue("title-bar-style", "kaizian"))
      options: [
        { value: "kaizian", label: "Kaizian" },
        { value: "circles", label: "Circles" },
        { value: "gnome", label: "GNOME" }
      ]
      onPicked: function(next) { page.app.setHypr("title-bar-style", next) }
      changed: page.app.isChanged("title-bar-style")
      onResetRequested: page.app.resetSetting("title-bar-style")
    }

    Ui.ChoiceRow {
      label: "Circle colors"
      description: String(page.app.hyprValue("title-bar-circle-colors", "theme")) === "classic"
        ? "The theme's own red, yellow and green, as on macOS. They change with the theme."
        : "Three tones of the theme's accent, such as Kaizian's purples. They change with the theme."
      visible: String(page.app.hyprValue("title-bar-style", "kaizian")) === "circles"
      enabled: titleBarGroup.on
      value: String(page.app.hyprValue("title-bar-circle-colors", "theme"))
      options: [
        { value: "theme", label: "Theme" },
        { value: "classic", label: "Red, yellow, green" }
      ]
      onPicked: function(next) { page.app.setHypr("title-bar-circle-colors", next) }
      changed: page.app.isChanged("title-bar-circle-colors")
      onResetRequested: page.app.resetSetting("title-bar-circle-colors")
    }

    Ui.ChoiceRow {
      label: "Buttons corner"
      description: String(page.app.hyprValue("title-bar-buttons", "right")) === "left"
        ? "Close, minimize and maximize from the corner inward, as on macOS. A layout preset sets this too."
        : "Close, maximize and minimize from the corner inward, as on Windows. A layout preset sets this too."
      enabled: titleBarGroup.on
      value: String(page.app.hyprValue("title-bar-buttons", "right"))
      options: [
        { value: "right", label: "Right" },
        { value: "left", label: "Left" }
      ]
      onPicked: function(next) { page.app.setHypr("title-bar-buttons", next) }
      changed: page.app.isChanged("title-bar-buttons")
      onResetRequested: page.app.resetSetting("title-bar-buttons")
    }

    Ui.SwitchRow {
      id: closeRow
      label: "Close button"
      description: page.app.hyprValue("title-bar-close", true) === true
        ? "Closes the window."
        : "Hidden: windows close with Super + W, or from the app's own menu."
      enabled: titleBarGroup.on
      checked: page.app.hyprValue("title-bar-close", true) === true
      onRequested: function(next) {
        if (next) {
          titleBarGroup.askCloseOff = false
          page.app.setHypr("title-bar-close", "true")
        } else {
          // Not yet: the switch stays on until the warning is answered.
          closeRow.asked = false
          titleBarGroup.askCloseOff = true
        }
      }
      changed: page.app.isChanged("title-bar-close")
      onResetRequested: page.app.resetSetting("title-bar-close")
    }

    Ui.NoticeRow {
      visible: titleBarGroup.askCloseOff
      urgent: true
      glyph: "󰀦"
      label: "Hide the close button?"
      description: "Without it, a window closes only with Super + W or from the app's own menu. Apps that draw no menu of their own can then only be closed from the keyboard."
      actionText: "Hide close"
      dismissable: true
      onTriggered: {
        titleBarGroup.askCloseOff = false
        page.app.setHypr("title-bar-close", "false")
      }
      onDismissed: titleBarGroup.askCloseOff = false
    }

    Ui.SwitchRow {
      label: "Minimize button"
      description: titleBarGroup.canMinimize
        ? "Sends the window to the dock or taskbar."
        : "Shown only in a layout with a dock or taskbar to minimize to; this one has neither."
      enabled: titleBarGroup.on
      checked: page.app.hyprValue("title-bar-minimize", true) === true
      onRequested: function(next) { page.app.setHypr("title-bar-minimize", next ? "true" : "false") }
      changed: page.app.isChanged("title-bar-minimize")
      onResetRequested: page.app.resetSetting("title-bar-minimize")
    }

    Ui.SwitchRow {
      label: "Maximize button"
      description: "Fills the screen and back. Double-clicking the bar does the same."
      enabled: titleBarGroup.on
      checked: page.app.hyprValue("title-bar-maximize", true) === true
      onRequested: function(next) { page.app.setHypr("title-bar-maximize", next ? "true" : "false") }
      changed: page.app.isChanged("title-bar-maximize")
      onResetRequested: page.app.resetSetting("title-bar-maximize")
    }

    Ui.SwitchRow {
      label: "Tile button"
      description: "Puts a floating window back into the tiling. Super + T floats it again."
      enabled: titleBarGroup.on
      checked: page.app.hyprValue("title-bar-tile", false) === true
      onRequested: function(next) { page.app.setHypr("title-bar-tile", next ? "true" : "false") }
      changed: page.app.isChanged("title-bar-tile")
      onResetRequested: page.app.resetSetting("title-bar-tile")
    }

    Ui.ChoiceRow {
      label: "Title"
      description: "Where the window's name sits on the bar."
      enabled: titleBarGroup.on
      value: String(page.app.hyprValue("title-bar-title-align", "center"))
      options: [
        { value: "center", label: "Centered" },
        { value: "left", label: "Left" }
      ]
      onPicked: function(next) { page.app.setHypr("title-bar-title-align", next) }
      changed: page.app.isChanged("title-bar-title-align")
      onResetRequested: page.app.resetSetting("title-bar-title-align")
    }

    Ui.NumberRow {
      label: "Title bar height"
      suffix: "px"
      enabled: titleBarGroup.on
      value: page.app.hyprValue("title-bar-height", 30)
      from: 20
      to: 48
      onCommitted: function(next) { page.app.setHypr("title-bar-height", next) }
      changed: page.app.isChanged("title-bar-height")
      onResetRequested: page.app.resetSetting("title-bar-height")
    }
  }

  Ui.SettingGroup {
    title: "Snapping"

    // "Enabled": the heading has already said which setting this is.
    Ui.SwitchRow {
      label: "Enabled"
      description: "Snap floating windows to each other and to screen edges."
      checked: page.app.hyprValue("snap", false) === true
      onRequested: function(next) { page.app.setHypr("snap", next ? "true" : "false") }
      changed: page.app.isChanged("snap")
      onResetRequested: page.app.resetSetting("snap")
    }

    Ui.NumberRow {
      label: "Snap distance"
      description: "How close a floating window gets before it snaps to another."
      suffix: "px"
      enabled: page.app.hyprValue("snap", false) === true
      value: page.app.hyprValue("snap-window-gap", 10)
      from: 0
      to: 50
      onCommitted: function(next) { page.app.setHypr("snap-window-gap", next) }
      changed: page.app.isChanged("snap-window-gap")
      onResetRequested: page.app.resetSetting("snap-window-gap")
    }

    Ui.NumberRow {
      label: "Snap to edges"
      description: "How close a floating window gets before it snaps to a screen edge."
      suffix: "px"
      enabled: page.app.hyprValue("snap", false) === true
      value: page.app.hyprValue("snap-monitor-gap", 10)
      from: 0
      to: 50
      onCommitted: function(next) { page.app.setHypr("snap-monitor-gap", next) }
      changed: page.app.isChanged("snap-monitor-gap")
      onResetRequested: page.app.resetSetting("snap-monitor-gap")
    }
  }

  // Window zones (kaizian-zones): its own group, kept by kaizian-zones in
  // ~/.config/kaizian/zones.json and written through `set zones:<name>`.
  Ui.SettingGroup {
    id: zonesGroup
    title: "Zones"
    readonly property var values: page.app.zonesValues
    readonly property bool edges: values.edges !== false
    readonly property bool hover: values.hover !== false
    readonly property var stored: Array.isArray(values.layouts) ? values.layouts : layouts.map(function(l) { return l.id })
    // What was last asked for, until the state read brings it back: a second chip clicked
    // before then must start from the first click, not from the list before it.
    property var asked: null
    readonly property var shown: asked !== null ? asked : stored
    onStoredChanged: if (asked !== null && asked.join(",") === stored.join(",")) asked = null
    // The picker's layouts, as org.kaizian.zones' ZonesModel.js has them.
    readonly property var layouts: [
      { id: "halves", name: "Halves" }, { id: "sixty-forty", name: "60 / 40" },
      { id: "thirds", name: "Thirds" }, { id: "two-thirds", name: "Two thirds" },
      { id: "quarters", name: "Quarters" }, { id: "one-and-two", name: "One and two" },
      { id: "maximized", name: "Maximized" }
    ]
    // Super + Z as the Keybindings page lists it, wherever it was moved to.
    readonly property string pickerKeys: {
      var items = page.app.bindings.items !== undefined ? page.app.bindings.items : []
      for (var i = 0; i < items.length; i++)
        if (String(items[i].description) === "Zone layouts for the window") return String(items[i].keys)
      return ""
    }
    note: page.app.zones.floatingInUse === true
      ? "Zones work on workspaces in Floating mode: halves, quarters and the layouts below, for floating windows."
      : "No workspace is in Floating mode, so these wait: Super + L makes a workspace floating, and Settings > System Layout makes Floating the default."

    function toggleLayout(id) {
      var next = zonesGroup.shown.indexOf(id) >= 0
        ? zonesGroup.shown.filter(function(x) { return x !== id })
        : zonesGroup.shown.concat([id])
      if (next.length === 0) return
      // In the picker's order, as kaizian-zones keeps them.
      next = zonesGroup.layouts.map(function(l) { return l.id }).filter(function(x) { return next.indexOf(x) >= 0 })
      zonesGroup.asked = next
      page.app.setZones("layouts", next)
    }

    Ui.SwitchRow {
      label: "Keyboard zones"
      description: "Super + Left and Right snap the window to a half, then a quarter with Up or Down; Super + Up maximizes, Super + Down brings it back. Off, they move the focus as on tiled workspaces."
      checked: zonesGroup.values.keys !== false
      onRequested: function(next) { page.app.setZones("keys", next ? "true" : "false") }
      changed: page.app.isChanged("zones:keys")
      onResetRequested: page.app.resetSetting("zones:keys")
    }

    Ui.SwitchRow {
      label: "Snap at screen edges"
      description: "A window dragged by its title bar to the left or right edge takes that half, to a corner that quarter, to the top edge the whole screen."
      checked: zonesGroup.edges
      onRequested: function(next) { page.app.setZones("edges", next ? "true" : "false") }
      changed: page.app.isChanged("zones:edges")
      onResetRequested: page.app.resetSetting("zones:edges")
    }

    Ui.SwitchRow {
      label: "Zone preview"
      description: "While you drag, an outline shows the zone the window will take."
      enabled: zonesGroup.edges
      checked: zonesGroup.values.preview !== false
      onRequested: function(next) { page.app.setZones("preview", next ? "true" : "false") }
      changed: page.app.isChanged("zones:preview")
      onResetRequested: page.app.resetSetting("zones:preview")
    }

    Ui.NumberRow {
      label: "Edge width"
      description: "How close to the screen's edge the pointer has to be."
      suffix: "px"
      enabled: zonesGroup.edges
      value: zonesGroup.values.edgeWidth !== undefined ? zonesGroup.values.edgeWidth : 10
      from: 2
      to: 60
      onCommitted: function(next) { page.app.setZones("edgeWidth", next) }
      changed: page.app.isChanged("zones:edgeWidth")
      onResetRequested: page.app.resetSetting("zones:edgeWidth")
    }

    Ui.SettingRow {
      label: "Layouts"
      description: "The ones the zone layouts picker shows. One always stays."
      changed: page.app.isChanged("zones:layouts")
      onResetRequested: page.app.resetSetting("zones:layouts")

      Flow {
        anchors.right: parent.right
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: zonesGroup.layouts

          delegate: Ui.Chip {
            required property var modelData
            text: modelData.name
            on: zonesGroup.shown.indexOf(modelData.id) >= 0
            onClicked: zonesGroup.toggleLayout(modelData.id)
          }
        }
      }
    }

    Ui.SwitchRow {
      label: "Offer other windows"
      description: "After you snap a window with Super and the arrows, by dragging it to a screen edge or from a layout, each zone left empty offers this workspace's other windows, the minimized ones too, as Snap Assist does on Windows."
      checked: zonesGroup.values.offer !== false
      onRequested: function(next) { page.app.setZones("offer", next ? "true" : "false") }
      changed: page.app.isChanged("zones:offer")
      onResetRequested: page.app.resetSetting("zones:offer")
    }

    Ui.SwitchRow {
      label: "Resize snapped windows together"
      description: "Windows snapped side by side share their edges: drag the edge between them, or press Super and minus or equal, and the neighbors stay flush. Taking one out of its zone leaves the others where they are."
      checked: zonesGroup.values.groups !== false
      onRequested: function(next) { page.app.setZones("groups", next ? "true" : "false") }
      changed: page.app.isChanged("zones:groups")
      onResetRequested: page.app.resetSetting("zones:groups")
    }

    Ui.SwitchRow {
      label: "Make room for another snapped window"
      description: "Snap a window with Super and the arrows, or by dragging it, to a corner another snapped window holds, and the layout grows to fit: two halves become one and two, then quarters, the windows already there moving over."
      checked: zonesGroup.values.reflow !== false
      onRequested: function(next) { page.app.setZones("reflow", next ? "true" : "false") }
      changed: page.app.isChanged("zones:reflow")
      onResetRequested: page.app.resetSetting("zones:reflow")
    }

    Ui.SwitchRow {
      label: "Picker on the maximize button"
      description: page.titleBars
        ? "Resting the pointer on a window's maximize button opens the picker for that window."
        : "Needs title bars, which come with the kaizian-hyprbars package."
      enabled: page.titleBars
      checked: zonesGroup.hover
      onRequested: function(next) { page.app.setZones("hover", next ? "true" : "false") }
      changed: page.app.isChanged("zones:hover")
      onResetRequested: page.app.resetSetting("zones:hover")
    }

    Ui.NumberRow {
      label: "Wait before it opens"
      suffix: "ms"
      enabled: page.titleBars && zonesGroup.hover
      value: zonesGroup.values.hoverDelay !== undefined ? zonesGroup.values.hoverDelay : 500
      from: 150
      to: 2000
      step: 50
      onCommitted: function(next) { page.app.setZones("hoverDelay", next) }
      changed: page.app.isChanged("zones:hoverDelay")
      onResetRequested: page.app.resetSetting("zones:hoverDelay")
    }

    Ui.SettingRow {
      label: "Picker shortcut"
      description: zonesGroup.pickerKeys !== ""
        ? "Changed on the Keybindings page, as every other shortcut."
        : "Not bound: the Keybindings page can give it a key."
      navKeys: [{ key: "↵", label: "Open Keybindings" }]
      onNavActivate: page.app.pageId = "bindings"

      Row {
        anchors.right: parent.right
        spacing: Style.space(8)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          visible: zonesGroup.pickerKeys !== ""
          textFormat: Text.PlainText
          text: zonesGroup.pickerKeys
          color: Ui.Palette.foreground
          font.family: Ui.Palette.fontFamily
          font.pixelSize: Style.font.body
        }

        Ui.Chip {
          text: "Keybindings…"
          onClicked: page.app.pageId = "bindings"
        }
      }
    }
  }

  Ui.SettingGroup {
    id: altTab
    title: "Alt-Tab"
    // Both switches are kept on the Workspaces widget's entry on the bar.
    readonly property var workspaces: page.app.barState.workspaces !== undefined
      ? page.app.barState.workspaces : ({})
    readonly property bool onBar: workspaces.onBar !== false

    Ui.SwitchRow {
      label: "Only this workspace"
      description: !altTab.onBar
        ? "Add Workspaces to the bar to change this: the setting is kept with its widget."
        : "Alt-Tab shows the windows of the workspace you are on, and the minimized ones. Off, it shows every window on every workspace and monitor."
      enabled: altTab.onBar
      checked: altTab.workspaces.altTabOnlyThisWorkspace === true
      onRequested: function(next) { page.app.set("alttab-this-workspace", next ? "true" : "false") }
      changed: page.app.isChanged("alttab-this-workspace")
      onResetRequested: page.app.resetSetting("alttab-this-workspace")
    }

    Ui.SwitchRow {
      label: "Scratchpad windows"
      description: "Alt-Tab includes windows kept on scratchpads. Minimized windows are always included."
      enabled: altTab.onBar && altTab.workspaces.altTabOnlyThisWorkspace !== true
      checked: altTab.workspaces.altTabScratchpads !== false
      onRequested: function(next) { page.app.set("alttab-scratchpads", next ? "true" : "false") }
      changed: page.app.isChanged("alttab-scratchpads")
      onResetRequested: page.app.resetSetting("alttab-scratchpads")
    }
  }

  Ui.SettingGroup {
    title: "Focus and depth"

    Ui.SwitchRow {
      label: "Full opacity"
      description: "Kaizian fades every window to 98.5%, which multiplies with the settings below. This clears it, so 100% is 100%."
      checked: page.app.hyprValue("opaque-windows", false) === true
      onRequested: function(next) { page.app.setHypr("opaque-windows", next ? "true" : "false") }
      changed: page.app.isChanged("opaque-windows")
      onResetRequested: page.app.resetSetting("opaque-windows")
    }

    Ui.PercentRow {
      label: "Active window opacity"
      description: "On floating workspaces the active window is always solid."
      value: page.app.hyprValue("active-opacity", 1)
      onCommitted: function(next) { page.app.setHypr("active-opacity", next) }
      changed: page.app.isChanged("active-opacity")
      onResetRequested: page.app.resetSetting("active-opacity")
    }

    Ui.PercentRow {
      label: "Inactive window opacity"
      description: "On floating workspaces, at least 90% with blur on and 94% without, so overlapping windows stay readable."
      value: page.app.hyprValue("inactive-opacity", 1)
      onCommitted: function(next) { page.app.setHypr("inactive-opacity", next) }
      changed: page.app.isChanged("inactive-opacity")
      onResetRequested: page.app.resetSetting("inactive-opacity")
    }

    Ui.PercentRow {
      label: "Fullscreen opacity"
      description: "Opacity while a window is fullscreen."
      value: page.app.hyprValue("fullscreen-opacity", 1)
      onCommitted: function(next) { page.app.setHypr("fullscreen-opacity", next) }
      changed: page.app.isChanged("fullscreen-opacity")
      onResetRequested: page.app.resetSetting("fullscreen-opacity")
    }

    Ui.SwitchRow {
      label: "Dim inactive windows"
      checked: page.app.hyprValue("dim-inactive", false) === true
      onRequested: function(next) { page.app.setHypr("dim-inactive", next ? "true" : "false") }
      changed: page.app.isChanged("dim-inactive")
      onResetRequested: page.app.resetSetting("dim-inactive")
    }

    Ui.PercentRow {
      label: "Dim strength"
      enabled: page.app.hyprValue("dim-inactive", false) === true
      value: page.app.hyprValue("dim-strength", 0.5)
      onCommitted: function(next) { page.app.setHypr("dim-strength", next) }
      changed: page.app.isChanged("dim-strength")
      onResetRequested: page.app.resetSetting("dim-strength")
    }

    Ui.PercentRow {
      label: "Special workspace dim"
      description: "Dimming applied behind a special workspace."
      value: page.app.hyprValue("dim-special", 0.2)
      onCommitted: function(next) { page.app.setHypr("dim-special", next) }
      changed: page.app.isChanged("dim-special")
      onResetRequested: page.app.resetSetting("dim-special")
    }

    Ui.PercentRow {
      label: "Dim around"
      description: "Dimming behind windows using the dimaround window rule."
      value: page.app.hyprValue("dim-around", 0.4)
      onCommitted: function(next) { page.app.setHypr("dim-around", next) }
      changed: page.app.isChanged("dim-around")
      onResetRequested: page.app.resetSetting("dim-around")
    }

    Ui.SwitchRow {
      label: "Dim behind modals"
      description: "Darkens a window while one of its dialogs is open."
      checked: page.app.hyprValue("dim-modal", true) === true
      onRequested: function(next) { page.app.setHypr("dim-modal", next ? "true" : "false") }
      changed: page.app.isChanged("dim-modal")
      onResetRequested: page.app.resetSetting("dim-modal")
    }
  }

  Ui.SettingGroup {
    title: "Animations"

    // The menu's Animations On / Off: Hyprland's and the shell's own motion
    // (the menu, msn-ctrl). Blur and shadows are on the Effects page.
    Ui.SwitchRow {
      label: "Enabled"
      description: "Windows, workspaces, the menu and the overview move instead of jumping. The same switch as Animations On / Off in the menu."
      checked: page.app.hyprValue("animations", true) === true
      onRequested: function(next) { page.app.setHypr("animations", next ? "true" : "false") }
      changed: page.app.isChanged("animations")
      onResetRequested: page.app.resetSetting("animations")
    }

    Ui.FactorRow {
      label: "Speed"
      description: "A multiplier over the animation set Kaizian ships. Higher is faster."
      enabled: page.app.hyprValue("animations", true) === true
      minimum: 0.25
      maximum: 3
      value: page.app.hyprValue("animation-speed", 1)
      onCommitted: function(next) { page.app.setHypr("animation-speed", next) }
      changed: page.app.isChanged("animation-speed")
      onResetRequested: page.app.resetSetting("animation-speed")
    }

    Ui.SwitchRow {
      label: "Wrap workspaces"
      description: "Slides the short way when moving between the first and last workspace."
      enabled: page.app.hyprValue("animations", true) === true
      checked: page.app.hyprValue("animations-wraparound", false) === true
      onRequested: function(next) { page.app.setHypr("animations-wraparound", next ? "true" : "false") }
      changed: page.app.isChanged("animations-wraparound")
      onResetRequested: page.app.resetSetting("animations-wraparound")
    }
  }

  Ui.SettingGroup {
    title: "Beyond these settings"

    Ui.ActionRow {
      label: "Window rules and animations"
      description: "Open looknfeel.lua for anything this page does not cover."
      buttonText: "Edit…"
      onTriggered: page.app.run(["menu", "run", "style.hyprland"])
    }
  }
}
