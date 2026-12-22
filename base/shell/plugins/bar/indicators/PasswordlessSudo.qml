import QtQuick
import Quickshell.Io
import qs.Commons

// Passwordless sudo is on (kaizian-sudo-passwordless, which also refreshes
// this on expiry); a click turns it off.
PasswordlessIndicator {
  id: root

  statusCommand: ["kaizian-sudo-passwordless", "--active"]
  activeText: "󰟵"
  activeTooltipText: I18n.t("bar.disablePasswordlessSudo")

  Process {
    id: disableProc
    command: ["kaizian-sudo-passwordless", "--disable"]
    onExited: function(exitCode, exitStatus) {
      if ((exitCode !== 0 || exitStatus !== 0) && root.bar)
        Util.execArgv(["kaizian-notification-send", I18n.t("bar.passwordlessSudoDisableFailed"), I18n.t("bar.passwordlessSudoDisableFailedBody")])
      if (root.indicatorHost) root.indicatorHost.refresh()
      else root.refresh()
    }
  }

  onPressed: function() {
    if (!root.bar || disableProc.running || !root.granted) return
    disableProc.running = true
  }
}
