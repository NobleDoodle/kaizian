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

  }

  Ui.SettingGroup {
    title: "AI"
    note: "Off takes AI off the desktop: the Agents widget, the AI shortcuts, the Agent and AI web app launchers, and Install > AI in the menu. Nothing is uninstalled. Dictation is separate and stays."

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
