import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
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
  // What is on screen: a preset, a saved layout (the one last loaded or saved, until something
  // changes) or custom. A kaizian-layout too old to say has only its preset.
  readonly property var active: layoutState.active ? layoutState.active : ({ kind: "preset", id: currentPreset })
  readonly property var savedLayouts: Array.isArray(layoutState.saved) ? layoutState.saved : []
  // The saved layout whose name is being changed, by id; empty when none is.
  property string renaming: ""
  readonly property var renamingLayout: {
    for (var i = 0; i < savedLayouts.length; i++)
      if (String(savedLayouts[i].id) === renaming) return savedLayouts[i]
    return null
  }

  // kaizian-layout's own rule for a file name, so the page can ask before replacing one.
  function slugFor(name) {
    var s = String(name || "")
    if (typeof s.normalize === "function") s = s.normalize("NFKD").replace(/[\u0300-\u036f]/g, "")
    return s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 64).replace(/-+$/, "")
  }

  function savedNamed(name) {
    var slug = slugFor(name)
    for (var i = 0; i < savedLayouts.length; i++)
      if (slug !== "" && String(savedLayouts[i].id) === slug) return savedLayouts[i]
    return null
  }

  function saveAs(raw) {
    var name = String(raw || "").trim()
    if (name === "") return
    var existing = savedNamed(name)
    if (existing) {
      page.app.askConfirm("Replace the saved layout \u201c" + existing.name + "\u201d with the layout on screen?",
        "Replace", function() { page.app.run(["layout", "save", name, "--force"]) })
    } else {
      page.app.run(["layout", "save", name])
    }
  }

  function savedTagline(item) {
    if (item.broken === true) return "Cannot be read"
    var missing = Array.isArray(item.missing) ? item.missing.length : 0
    var from = item.presetName ? "From " + item.presetName : "Saved layout"
    return missing > 0 ? from + " \u00b7 " + missing + (missing === 1 ? " widget" : " widgets") + " not installed" : from
  }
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

        delegate: LayoutPreviewCard {
          required property var modelData
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(124)
          layoutId: String(modelData.id)
          title: String(modelData.name)
          tagline: String(modelData.tagline)
          selected: page.active.kind === "preset" && String(page.active.id) === String(modelData.id)
          onPicked: function(id) { page.app.run(["layout", "apply", id]) }
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Custom"
    note: page.savedLayouts.length === 0 && page.active.kind !== "custom"
      ? "Save the layout on screen under a name to come back to it: the bar and its widgets, the dock and its apps, the taskbar, the window mode and the title bar buttons. Theme, wallpaper and fonts stay as they are."
      : "Your saved layouts. Click one to load it; the bar, dock, taskbar, window mode and title bar buttons change live."

    // A Flow, not a grid: it places the cards that are shown and nothing else, and a card is
    // as wide as a preset's however few there are.
    Flow {
      id: savedGrid
      width: parent.width
      spacing: Style.space(10)
      visible: page.active.kind === "custom" || page.savedLayouts.length > 0
      readonly property real cardWidth: Math.floor((width - spacing * 3) / 4)

      // What is on screen when it is neither a preset nor a saved layout.
      Ui.SavedLayoutCard {
        visible: page.active.kind === "custom"
        width: savedGrid.cardWidth
        height: Style.space(152)
        layoutId: ""
        title: "Custom"
        tagline: "Changed, not saved"
        selected: true
        showActions: false
        barPosition: String((page.layoutState.bar && page.layoutState.bar.position) || "top")
        barCompact: page.layoutState.bar !== undefined && page.layoutState.bar.compact === true
        taskbar: page.hasTaskbar
        dockEnabled: page.dockCfg.enabled === true
        dockPosition: String(page.dockCfg.position || "bottom")
        dockMode: String(page.dockCfg.mode || "floating")
      }

      Repeater {
        model: page.savedLayouts

        delegate: Ui.SavedLayoutCard {
          required property var modelData
          width: savedGrid.cardWidth
          height: Style.space(152)
          layoutId: String(modelData.id)
          title: String(modelData.name || modelData.id)
          tagline: page.savedTagline(modelData)
          broken: modelData.broken === true
          selected: page.active.kind === "saved" && String(page.active.id) === String(modelData.id)
          renaming: page.renaming === String(modelData.id)
          barPosition: String((modelData.bar && modelData.bar.position) || "top")
          barCompact: modelData.bar !== undefined && modelData.bar.compact === true
          taskbar: modelData.bar !== undefined && modelData.bar.taskbar === true
          dockEnabled: modelData.dock !== undefined && modelData.dock.enabled === true
          dockPosition: String((modelData.dock && modelData.dock.position) || "bottom")
          dockMode: String((modelData.dock && modelData.dock.mode) || "floating")
          onPicked: function(id) { page.app.run(["layout", "load", id]) }
          // Off first, so the box is made again with this layout's name.
          onRenameRequested: function(id) {
            var next = page.renaming === id ? "" : id
            page.renaming = ""
            if (next !== "") Qt.callLater(function() { page.renaming = next })
          }
          onDeleteRequested: function(id) {
            var name = String(modelData.name || id)
            page.app.askConfirm("Delete the saved layout \u201c" + name + "\u201d? The layout on screen stays as it is.",
              "Delete", function() {
                if (page.renaming === id) page.renaming = ""
                page.app.run(["layout", "delete", id])
              })
          }
        }
      }
    }

    Ui.TextRow {
      label: "Save current layout"
      description: "A name for the layout on screen. A name already saved asks before it is replaced."
      placeholder: "Name"
      buttonText: "Save"
      clearOnCommit: true
      onCommitted: function(next) { page.saveAs(next) }
    }

    // Shown while a card's Rename is on, made afresh for each so the box starts with that
    // layout's name. Leaving it as it was, or empty, renames nothing.
    Loader {
      width: parent.width
      active: page.renamingLayout !== null
      visible: active
      sourceComponent: Ui.TextRow {
        width: parent ? parent.width : 0
        label: page.renamingLayout ? "Rename \u201c" + page.renamingLayout.name + "\u201d" : "Rename"
        description: "Its new name. Rename again on its card to leave it as it is."
        value: page.renamingLayout ? String(page.renamingLayout.name) : ""
        placeholder: "Name"
        buttonText: "Rename"
        onCommitted: function(next) {
          var item = page.renamingLayout
          var name = String(next || "").trim()
          if (!item || name === "" || name === String(item.name)) return
          page.renaming = ""
          page.app.run(["layout", "rename", String(item.id), name])
        }
      }
    }
  }

  Ui.SettingGroup {
    title: "Window Behavior"

    Ui.ChoiceRow {
      label: "Window mode"
      description: "Tiling by default. A change reaches every workspace at once; when some have another layout, you are asked first."
      value: page.windowMode
      options: [
        { value: "dwindle", label: "Tiling (Default)" },
        { value: "floating", label: "Floating" },
        { value: "scrolling", label: "Scrolling" }
      ]
      onPicked: function(next) { page.app.pickWindowMode(next) }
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
