import QtQuick
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
Ui.SectionBody {
  id: page
  property var app: null
  Ui.SettingGroup {
    title: "Applications"
    note: "An app you have not installed yet is set up the first time you pick it."

    Ui.PickerRow {
      label: "Browser"
      value: page.app.group("browser").current
      options: page.app.groupOptions("browser")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.browser." + next]) }
    }

    Ui.PickerRow {
      label: "File manager"
      value: page.app.group("files").current
      options: page.app.groupOptions("files")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.files." + next]) }
    }

    Ui.PickerRow {
      label: "Terminal"
      value: page.app.group("terminal").current
      options: page.app.groupOptions("terminal")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.terminal." + next]) }
    }

    Ui.PickerRow {
      label: "Editor"
      value: page.app.group("editor").current
      options: page.app.groupOptions("editor")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.editor." + next]) }
    }

    Ui.PickerRow {
      label: "Media player"
      value: page.app.group("media").current
      options: page.app.groupOptions("media")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.media." + next]) }
    }

    Ui.PickerRow {
      label: "Image viewer"
      value: page.app.group("image").current
      options: page.app.groupOptions("image")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.image." + next]) }
    }

  }

  Ui.SettingGroup {
    id: dictationGroup
    readonly property var voxtype: page.app.group("dictation").voxtype || ({})
    readonly property string voxtypeSize: {
      var gb = Number(voxtype.bytes || 0) / 1e9
      return gb >= 1 ? gb.toFixed(1) + " GB" : Math.max(1, Math.round(gb * 1000)) + " MB"
    }
    title: "Dictation"
    note: "Speech to text that runs 100% on this computer. Off runs nothing in the background and binds no dictation keys. Voxtype deleted? Picking it downloads it again, with its speech model (about 1 GB)."

    Ui.PickerRow {
      label: "Dictation"
      value: page.app.group("dictation").current || "off"
      options: page.app.groupOptions("dictation")
      onPicked: function(next) { page.app.run(["menu", "run", "setup.default.dictation." + next]) }
    }

    Ui.ActionRow {
      visible: dictationGroup.voxtype.installed === true && page.app.group("dictation").current !== "voxtype"
      label: "Delete Voxtype"
      description: "Voxtype and its Parakeet speech model, " + dictationGroup.voxtypeSize + " on disk. A terminal opens for your password."
      buttonText: "Delete"
      onTriggered: page.app.run(["menu", "run", "remove.dictation.voxtype"])
    }
  }

  Ui.SettingGroup {
    title: "AI"
    note: "Off takes AI off the desktop: the Agents widget, the AI shortcuts, the Agent and AI web app launchers, and Install > AI in the menu. Nothing is uninstalled. Dictation is separate, set above."

    Ui.SwitchRow {
      label: "AI features"
      checked: page.app.agentsState.ai !== false
      holdWhile: page.app.busy
      onRequested: function(next) { page.app.run(["agents", next ? "on" : "off"]) }
    }

    Ui.PickerRow {
      visible: page.app.agentsState.ai !== false
      label: "Coding agent"
      value: page.app.agentsState.current !== undefined ? String(page.app.agentsState.current) : ""
      options: page.app.agentOptions()
      onPicked: function(next) { page.app.run(["agents", "run", next]) }
    }
  }
}
