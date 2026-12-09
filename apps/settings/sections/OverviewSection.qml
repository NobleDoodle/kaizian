pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "../ui" as Ui

// Injected by the window when the page is loaded: the state every
// row reads, and the calls every control makes.
//
// The page the window opens on, and the only one that is not about a subject.
// It answers three questions in the order they are asked: is anything wrong,
// what do I flip several times a day, and what did I come here to start.
//
// Nothing here is a setting of its own. Every switch is Kaizian's, every
// notice points at the page that can actually fix it, and both are shown
// rather than kept — so this page cannot disagree with the bar.
Ui.SectionBody {
  id: page
  property var app: null

  readonly property var toggles: app.overview.toggles !== undefined ? app.overview.toggles : []

  readonly property var toggleGlyphs: ({
    "nightlight": "\uf186",
    "dnd": "\uf1f6",
    "awake": "\uf0f4",
    "dictation": "\uf130"
  })

  // Mostly the reader's, plus the one thing the window already knows about
  // itself. Nothing here re-reads what it is already holding.
  readonly property var updates: app.overview.updates !== undefined ? app.overview.updates : ({})
  readonly property var updatePlugins: updates.plugins !== undefined ? updates.plugins : []
  readonly property bool hasUpdates: (updates.kaizian !== undefined && updates.kaizian.length > 0)
    || updates.packages > 0 || updatePlugins.length > 0

  readonly property var attention: {
    var items = []
    var reported = app.overview.attention !== undefined ? app.overview.attention : []
    for (var i = 0; i < reported.length; i++) items.push(reported[i])

    if (app.selfBehind > 0)
      items.push({
        id: "self",
        title: "Settings is " + app.selfBehind
          + (app.selfBehind === 1 ? " commit behind" : " commits behind"),
        note: "Checked once this opening.",
        actionLabel: "Update",
        update: true
      })

    return items
  }

  readonly property string headerNote: attention.length === 0 ? ""
    : (attention.length === 1 ? "1 thing needs attention"
                              : attention.length + " things need attention")

  // Switch state is held in the running system — hyprsunset's temperature, the
  // shell's own do-not-disturb — so it can be changed from the bar or a
  // keybinding while this page is on screen. Polling is how the page agrees
  // with them rather than arguing.
  Timer {
    interval: 5000
    running: page.app.shown
    repeat: true
    triggeredOnStart: true
    onTriggered: page.app.pollOverview()
  }

  // First, and tiles across rather than rows down, with no heading over them.
  // They are the strip of chrome the page opens with rather than a section of
  // it: the question they
  // answer is *which of these are on*, asked of all four at once, and a filled
  // tile answers it from across the room where four knobs in a line do not.
  Ui.SettingGroup {
    // The tiles are the cards.
    Grid {
      id: toggleGrid
      width: parent.width
      columns: 4
      spacing: Style.space(10)

      Repeater {
        model: page.toggles

        Ui.ToggleTile {
          required property var modelData

          // Grid does not stretch what it lays out, so a tile is told its
          // share of the row.
          width: (toggleGrid.width - (toggleGrid.columns - 1) * toggleGrid.spacing)
            / toggleGrid.columns
          glyph: page.toggleGlyphs[modelData.id] !== undefined ? page.toggleGlyphs[modelData.id] : ""
          label: modelData.label
          note: modelData.note !== undefined ? modelData.note : ""
          checked: modelData.on === true
          // The command that owns the switch is the one that flips it, side
          // effects and all — starting hyprsunset, telling the bar to redraw.
          // Then the page asks again rather than assuming it worked.
          onRequested: {
            page.app.run(["overview", "toggle", modelData.id])
          }
        }
      }
    }
  }

  // Anything the reader would want to know before they got to whatever they
  // opened the window for. Gone entirely when there is nothing, heading and
  // all — not replaced by a note saying so. A section that reports its own
  // emptiness takes up room on every good day to reassure the reader on none
  // of them, and the page says it better by its absence: with nothing wrong,
  // the toggles run straight into the updates.
  Ui.SettingGroup {
    framed: true
    title: "Needs attention"
    visible: !searchEmpty && page.attention.length > 0

    Repeater {
      model: page.attention

      Ui.NoticeRow {
        required property var modelData

        label: modelData.title
        description: modelData.note !== undefined ? modelData.note : ""
        glyph: modelData.urgent === true ? "\uf071" : "\uf05a"
        urgent: modelData.urgent === true
        actionText: modelData.actionLabel !== undefined ? modelData.actionLabel : "Open"
        dismissable: modelData.id !== undefined

        onTriggered: {
          if (modelData.update === true) {
            if (page.app.selfId !== "") page.app.run(["plugin", "update", page.app.selfId])
          } else if (modelData.migrate === true) {
            page.app.run(["migrate", "start"])
          } else if (modelData.page !== undefined) {
            page.app.pageId = modelData.page
          } else if (modelData.action !== undefined) {
            page.app.pageId = modelData.action
          }
        }

        onDismissed: {
          page.app.run(["overview", "dismiss", modelData.id])
        }
      }
    }
  }

  // What is waiting, from three caches and no network. The note says when the
  // package list was last synced, because a count of updates is meaningless
  // without knowing how old it is.
  Ui.SettingGroup {
    framed: true
    title: "Updates"
    note: page.updates.checkedAt > 0
      ? "Mirrors last checked " + page.app.formatWhen(page.updates.checkedAt)
      : "Mirrors have not been checked yet."
    visible: !searchEmpty && page.hasUpdates

    // Kaizian's own packages, pulled out of the list and named as the thing
    // the reader actually thinks about.
    Ui.NoticeRow {
      visible: !searchHidden && page.updates.kaizian !== undefined && page.updates.kaizian.length > 0
      glyph: ""
      label: "Kaizian update"
      description: (page.updates.version ? "You are on " + page.updates.version : "Waiting")
        + (page.updates.channel ? " · " + page.updates.channel + " channel" : "")
      actionText: "Update"
      onTriggered: { page.app.run(["packages", "update"]); page.app.hide() }
    }

    Ui.NoticeRow {
      visible: !searchHidden && page.updates.packages > 0
      glyph: ""
      label: page.updates.packages === 1 ? "1 package" : page.updates.packages + " packages"
      description: "Waiting in the repositories."
      actionText: "Open Packages"
      onTriggered: page.app.pageId = "packages"
    }

    Ui.NoticeRow {
      visible: !searchHidden && page.updatePlugins.length > 0
      glyph: ""
      label: page.updatePlugins.length === 1 ? "1 plugin" : page.updatePlugins.length + " plugins"
      description: page.updatePlugins.join(" · ")
      actionText: "Open Plugins"
      onTriggered: page.app.pageId = "plugins"
    }
  }
}
