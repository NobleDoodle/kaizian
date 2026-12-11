# Kaizian: Welcome is the one first-login greeting. It walks through the layout
# and default apps, and its last page offers what the old first-run toasts did
# (user guide, keybindings, theme, Wi-Fi, fingerprint), so none are sent here.
# No AI is the default: hide the agent and AI web app launchers made since the
# image seeded it (kaizian ai off keeps the widget's saved place).
kaizian-toggle-enabled ai-off && kaizian-ai off >/dev/null 2>&1
command -v kaizian-welcome >/dev/null && setsid kaizian-welcome --first-run >/dev/null 2>&1 &
