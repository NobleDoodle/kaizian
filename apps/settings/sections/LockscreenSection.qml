import QtQuick
import "../ui" as Ui

// Lockscreen > Design: inline design preview, design picker, image-only Preview,
// favorites/theme sync, and the Lockscreen Settings and designer launchers.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var st: page.app && page.app.lockscreenState ? page.app.lockscreenState : ({})
  readonly property bool loaded: !!(page.app && page.app.lockscreenLoaded)
  readonly property bool available: st.available !== false
  readonly property var status: st.status || ({})
  readonly property string designId: String(status.design || "")
  readonly property var current: {
    var list = st.designs || []
    for (var i = 0; i < list.length; i++) if (list[i].id === designId) return list[i]
    return { id: designId, name: designId, description: "" }
  }
  readonly property bool favorite: (st.favorites || []).indexOf(designId) !== -1

  Ui.SettingGroup {
    title: "Lock screen"
    note: "Lockscreen Settings is not running, so the lock screen cannot be set from here. Run kaizian restart shell, then open this page again."
    visible: page.loaded && !page.available
  }

  Ui.SettingGroup {
    title: "Design"
    visible: page.available

    Ui.LockscreenPreview {
      id: previewCard
      app: page.app
      st: page.st
    }

    Ui.PickerRow {
      label: "Design"
      description: page.current.description || ""
      searchable: true
      value: page.designId
      options: (page.st.designs || []).map(function(d) { return { value: d.id, label: d.name } })
      onPicked: function(id) { page.app.lockscreenCall("setDesign", [id]) }
    }

    Ui.ActionRow {
      label: "Preview"
      description: "Show a full-screen static image of this design. Click or press Esc to close."
      buttonText: "Preview"
      onTriggered: previewCard.openImagePreview()
    }

    Ui.SwitchRow {
      label: "Favorite"
      description: "Favorites are listed first in Lockscreen Settings, and are the designs that take turns."
      checked: page.favorite
      onRequested: page.app.lockscreenCall("toggleFavorite", [page.designId])
    }

    Ui.SwitchRow {
      label: "Design follows the theme"
      description: page.st.followTheme ? "Each theme remembers its own design and switches with it."
                                       : "The same design shows whichever theme is active."
      checked: page.st.followTheme === true
      onRequested: function(next) { page.app.lockscreenCall("setFollowTheme", [next ? "on" : "off"]) }
    }

    Ui.ChoiceRow {
      label: "Rotate designs"
      description: page.st.rotateDesigns === "off" || !page.st.rotateDesigns ? "The same design every time."
        : (page.st.favorites || []).length < 2 ? "Star at least two designs as favorites and they take turns."
        : "Your favorites take turns."
      value: page.st.rotateDesigns || "off"
      options: [{ value: "off", label: "Off" }, { value: "lock", label: "Every lock" }, { value: "day", label: "Every day" }]
      onPicked: function(v) { page.app.lockscreenCall("setRotateDesigns", [v]) }
    }

    Ui.ActionRow {
      label: "Lock now"
      description: "Lock the screen with this design."
      buttonText: "Lock"
      onTriggered: page.app.lockscreenCall("lock", [])
    }
  }

  Ui.SettingGroup {
    title: "Browse and create"
    visible: page.available

    Ui.ActionRow {
      label: "Browse designs"
      description: "Every design with a live preview, by style, animation, season and favorites."
      buttonText: "Open"
      onTriggered: page.app.lockscreenCall("exploreFull", [])
    }

    Ui.ActionRow {
      label: "Side panel"
      description: "The quick picker: the design in use drawn live, and the list under it."
      buttonText: "Open"
      onTriggered: page.app.lockscreenCall("explorePanel", [])
    }

    Ui.ActionRow {
      label: "Visual designer"
      description: "Lay out a lock screen of your own, or edit one you made there."
      buttonText: "Design"
      onTriggered: page.app.lockscreenCall("openDesigner", [])
    }

    Ui.ActionRow {
      label: "Code editor"
      description: "Copy the current design into ~/.config/kaizian/lock-designs and edit its QML, with a live preview."
      buttonText: "Edit code"
      onTriggered: page.app.lockscreenCall("customize", [page.designId])
    }

    Ui.ActionRow {
      label: "Clip design"
      description: "A design made from a video of your own, played as you unlock."
      buttonText: "Choose video"
      onTriggered: page.app.lockscreenCall("newClipDesign", [])
    }
  }
}
