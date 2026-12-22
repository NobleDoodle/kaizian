#!/usr/bin/env bash
# Rows of the System Menu (base/default/kaizian/kaizian-menu.jsonc) whose conditions read the
# account's files, run against a scratch home: Remove > Web App and Remove > TUI show only when
# there is something their commands remove, and the default-editor group offers every editor
# kaizian-default-editor takes. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
    if [[ $2 == "$3" ]]; then echo "ok    $1"
    else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"
apps=$HOME/.local/share/applications
mkdir -p "$apps"

# row <id> <field>: the field of a menu row.
row() {
    python3 -I - "$REPO/base/default/kaizian/kaizian-menu.jsonc" "$1" "$2" <<'PY'
import json, re, sys
raw = open(sys.argv[1], encoding="utf-8").read()
menu = json.loads(re.sub(r",(\s*[}\]])", r"\1", "\n".join(l for l in raw.splitlines() if not re.match(r"^\s*//", l))))
print(menu.get(sys.argv[2], {}).get(sys.argv[3], ""))
PY
}
# shows <id>: whether the row's `when` holds in the scratch home.
shows() { bash -c "$(row "$1" when)" >/dev/null 2>&1 && echo yes || echo no; }
desktop() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$1" "$2" >"$apps/$1.desktop"; }

is "no web apps: Remove > Web App is hidden" no "$(shows remove.webapp)"
desktop Other 'chromium --app=https://example.com'
is "another launcher's web app, which kaizian-webapp-remove leaves: hidden" no "$(shows remove.webapp)"
desktop Mail 'kaizian-launch-webapp https://mail.example.com'
is "a Kaizian web app: Remove > Web App shows" yes "$(shows remove.webapp)"

rm -f "$apps"/*.desktop
desktop Editor 'xdg-terminal-exec -e nvim'
desktop Other "\$TERMINAL -e htop"
is "terminal launchers that are not TUIs: Remove > TUI is hidden" no "$(shows remove.tui)"
desktop Btop 'xdg-terminal-exec --app-id=TUI.btop -e btop'
is "a TUI kaizian-tui-install made: Remove > TUI shows" yes "$(shows remove.tui)"

# Every editor kaizian-default-editor takes has a row that picks it.
editors=$(sed -nE 's/^# kaizian:args=\[(.*)\]$/\1/p' "$REPO/base/bin/kaizian-default-editor" | tr '|' '\n' | sort)
picked=$(python3 -I - "$REPO/base/default/kaizian/kaizian-menu.jsonc" <<'PY' | sort
import json, re, sys
raw = open(sys.argv[1], encoding="utf-8").read()
menu = json.loads(re.sub(r",(\s*[}\]])", r"\1", "\n".join(l for l in raw.splitlines() if not re.match(r"^\s*//", l))))
for key, value in menu.items():
    m = re.fullmatch(r"kaizian-default-editor (\S+)", value.get("action", "")) if key.startswith("setup.default.editor.") else None
    if m:
        print(m.group(1))
PY
)
is "every editor kaizian-default-editor takes has a menu row" "$editors" "$picked"
is "the Cursor row is checked when Cursor is the editor" '[[ "$(kaizian-default-editor)" == "cursor" ]]' \
    "$(row setup.default.editor.cursor checked)"

echo "defaults-menu: $failures failure(s)"
(( failures == 0 ))
