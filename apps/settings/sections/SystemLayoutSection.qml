import QtQuick
import QtQuick.Layouts
import qs.Commons
import "../ui" as Ui

// Zorin-Appearance-style System Layout configuration page: visual preset cards,
// Tiling/Floating window mode, and Kaizian Dock & Taskbar fine-tuning.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var layoutState: page.app && page.app.systemLayout ? page.app.systemLayout : ({})
  readonly property var presets: Array.isArray(layoutState.presets) && layoutState.presets.length > 0
    ? layoutState.presets
    : [
        { id: "kaizian", name: "Kaizian", tagline: "Floating top bar, no dock" },
        { id: "macos", name: "macOS", tagline: "Top bar, bottom floating dock" },
        { id: "win11", name: "Windows 11", tagline: "Bottom bar, centered apps" },
        { id: "ubuntu", name: "Ubuntu", tagline: "Top bar, left vertical dock" },
        { id: "elementary", name: "elementary", tagline: "Minimal top bar, centered dock" },
        { id: "chromeos", name: "ChromeOS", tagline: "Bottom shelf, centered apps" },
        { id: "compact", name: "Compact Island", tagline: "Centered floating bottom island" },
        { id: "cinnamon", name: "Cinnamon", tagline: "Bottom panel with window labels" }
      ]
  readonly property string currentPreset: String(layoutState.preset || "kaizian")
  readonly property string windowMode: String(layoutState.windowMode || "dwindle")
  readonly property var dockCfg: layoutState.dock ? layoutState.dock : ({})
  readonly property bool hasTaskbar: layoutState.bar !== undefined && layoutState.bar.taskbar === true
  readonly property bool dockUsed: dockCfg.enabled === true || (dockCfg.onFloating === true && !hasTaskbar)
  readonly property var taskbarCfg: layoutState.taskbar ? layoutState.taskbar : ({})

  Ui.SettingGroup {
    title: "Layout"
    note: "Pick a desktop layout. Bar placement, dock, and taskbar update live."

    GridLayout {
      width: parent.width
      columns: 4
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(10)

      Repeater {
        model: page.presets

        delegate: Ui.LayoutPreviewCard {
          required property var modelData
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(124)
          layoutId: String(modelData.id)
          title: String(modelData.name)
          tagline: String(modelData.tagline)
          selected: page.currentPreset === String(modelData.id)
          onPicked: function(id) { page.app.run(["layout", "apply", id]) }
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Window Behavior"

    Ui.ChoiceRow {
      label: "Window mode"
      description: "Kaizian keeps tiling active by default across every layout, or switch to floating."
      value: page.windowMode
      options: [
        { value: "dwindle", label: "Tiling (Default)" },
        { value: "floating", label: "Floating" },
        { value: "scrolling", label: "Scrolling" }
      ]
      onPicked: function(next) { page.app.run(["layout", "window-mode", next]) }
    }
  }

  Ui.SettingGroup {
    title: "Bar"

    Ui.ChoiceRow {
      label: "Bar style"
      description: "Float off the screen edge like a window, or pin flush to the edge."
      value: (page.app && page.app.barState && page.app.barState.floating !== undefined ? page.app.barState.floating : (page.layoutState.bar ? page.layoutState.bar.floating : true)) === false ? "pinned" : "floating"
      options: [
        { value: "floating", label: "Floating (Default)" },
        { value: "pinned", label: "Pinned to edge" }
      ]
      onPicked: function(next) { page.app.set("bar-floating", next === "floating" ? "true" : "false") }
    }

    Ui.ChoiceRow {
      label: "Icon size"
      description: "Adjust bar height and icon size across the panel."
      value: String((page.app && page.app.barState && page.app.barState.iconSize) || (page.layoutState.bar && page.layoutState.bar.iconSize) || "compact")
      options: [
        { value: "compact", label: "Compact (Default)" },
        { value: "medium", label: "Medium" },
        { value: "large", label: "Large" }
      ]
      onPicked: function(next) { page.app.set("bar-icon-size", next) }
    }
  }

  Ui.SettingGroup {
    id: dockGroup
    title: "Dock"

    Ui.SwitchRow {
      label: "Show dock"
      description: "Standalone application dock managed by the new Kaizian layout engine."
      checked: page.dockCfg.enabled === true
      onRequested: function(next) { page.app.run(["layout", "dock", "enabled", next ? "true" : "false"]) }
    }

    // Only a layout with neither a dock nor a taskbar has a use for it.
    Ui.SwitchRow {
      visible: !dockGroup.searchEmpty && page.dockCfg.enabled !== true && !page.hasTaskbar
      label: "Dock on floating workspaces"
      description: "Shows the dock while a workspace is floating, and lets windows be minimized to it."
      checked: page.dockCfg.onFloating === true
      onRequested: function(next) { page.app.run(["layout", "dock", "on-floating", next ? "true" : "false"]) }
    }

    Ui.ChoiceRow {
      visible: !dockGroup.searchEmpty && page.dockUsed
      label: "Position"
      value: String(page.dockCfg.position || "bottom")
      options: [
        { value: "bottom", label: "Bottom" },
        { value: "left", label: "Left" },
        { value: "right", label: "Right" },
        { value: "top", label: "Top" }
      ]
      onPicked: function(next) { page.app.run(["layout", "dock", "position", next]) }
    }

    Ui.ChoiceRow {
      visible: !dockGroup.searchEmpty && page.dockUsed
      label: "Style"
      description: "Floating pill centered on the edge, or full-edge panel."
      value: String(page.dockCfg.mode || "floating")
      options: [
        { value: "floating", label: "Floating" },
        { value: "panel", label: "Panel" }
      ]
      onPicked: function(next) { page.app.run(["layout", "dock", "mode", next]) }
    }

    Ui.ChoiceRow {
      visible: !dockGroup.searchEmpty && page.dockUsed
      label: "Visibility"
      description: "Intellihide keeps the dock visible until windows cover it."
      value: String(page.dockCfg.visibility || "intellihide")
      options: [
        { value: "always", label: "Always show" },
        { value: "intellihide", label: "Intellihide" },
        { value: "autohide", label: "Auto-hide" }
      ]
      onPicked: function(next) { page.app.run(["layout", "dock", "visibility", next]) }
    }

    Ui.ChoiceRow {
      visible: !dockGroup.searchEmpty && page.dockUsed
      label: "Icon size"
      value: String(page.dockCfg.iconSize !== undefined ? page.dockCfg.iconSize : 44)
      options: [
        { value: "36", label: "Compact (36)" },
        { value: "44", label: "Medium (44)" },
        { value: "52", label: "Large (52)" },
        { value: "60", label: "Extra Large (60)" }
      ]
      onPicked: function(next) { page.app.run(["layout", "dock", "icon-size", next]) }
    }

    Ui.SwitchRow {
      visible: !dockGroup.searchEmpty && page.dockUsed
      label: "Launcher button"
      description: "Show the Kaizian app launcher button on the dock."
      checked: page.dockCfg.showLauncher !== false
      onRequested: function(next) { page.app.run(["layout", "dock", "show-launcher", next ? "true" : "false"]) }
    }

    Ui.SwitchRow {
      visible: !dockGroup.searchEmpty && page.dockUsed && page.dockCfg.showLauncher !== false
      label: "Launcher at the end"
      description: "Put the launcher button after the apps (at the far end of a panel), as in Ubuntu."
      checked: page.dockCfg.launcherAtEnd === true
      onRequested: function(next) { page.app.run(["layout", "dock", "launcher-at-end", next ? "true" : "false"]) }
    }
  }

  Ui.SettingGroup {
    title: "Taskbar"

    Ui.SwitchRow {
      label: "Show window labels"
      description: "Display application titles beside icons when the taskbar widget is on the bar."
      checked: page.taskbarCfg.showLabels === true
      onRequested: function(next) { page.app.run(["layout", "taskbar", "show-labels", next ? "true" : "false"]) }
    }
  }
}
