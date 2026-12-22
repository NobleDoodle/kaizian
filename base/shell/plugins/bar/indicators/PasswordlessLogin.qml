import QtQuick
import qs.Commons

// Passwordless login is on (kaizian-setup-security-passwordless-login, which
// refreshes this when it changes); a click opens its --disable in a terminal.
PasswordlessIndicator {
  id: root

  statusCommand: ["kaizian-setup-security-passwordless-login", "--active"]
  activeText: ""
  activeTooltipText: I18n.t("bar.disablePasswordlessLogin")

  onPressed: function() {
    if (!root.bar || !root.granted) return
    root.bar.run("kaizian-launch-floating-terminal-with-presentation kaizian-setup-security-passwordless-login --disable")
  }
}
