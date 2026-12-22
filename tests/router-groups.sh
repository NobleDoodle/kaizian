#!/usr/bin/env bash
# The router's group list, laid out as on an installed system (the tree's commands, pkg/bin, and
# the real files in /usr/bin: bin/, the apps' launchers, the runner's wrapper): bare `kaizian`
# lists exactly the groups that hold a command it shows, each with a description, and
# `kaizian commands --check` fails on a description no command uses and on a listed group without
# one. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-router-groups.XXXXXX); trap 'rm -rf "$work"' EXIT
# Nothing reaches this machine's home: HOME and every XDG folder are in the scratch folder.
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share \
  XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

# install <dir>: the commands as the image lays them out.
install_tree() {
  local d=$1 f
  mkdir -p "$d/tree" "$d/usr-bin"
  cp -p "$REPO"/base/bin/* "$REPO"/pkg/bin/kaizian-pkg-* "$d/tree/"
  cp -p "$REPO"/bin/kaizian-{channel,update,version,last-update,debug,layout,window,zones} \
    "$REPO"/apps/settings/kaizian-settings "$REPO"/apps/welcome/kaizian-welcome \
    "$REPO"/apps/lockscreen/kaizian-lockscreen "$d/usr-bin/"
  sed -n "/cat > \/usr\/bin\/kaizian-runner <<'SH'/,/^SH\$/p" "$REPO/chroot/defaults.sh" | sed '1d;$d' >"$d/usr-bin/kaizian-runner"
  chmod +x "$d/usr-bin/kaizian-runner"
  for f in "$d"/tree/*; do [[ -e $d/usr-bin/${f##*/} ]] || ln -s "$f" "$d/usr-bin/${f##*/}"; done
}
run() { local d=$1; shift; KAIZIAN_SYSTEM_BIN_DIR=$d/usr-bin KAIZIAN_PACKAGED_BIN_DIR=$d/tree "$d/usr-bin/kaizian" "$@"; }

d=$work/installed
install_tree "$d"

listed=$(run "$d" | sed -n '/^Groups:$/,/^$/p' | sed '1d;$d')
listed_names=$(awk '{print $1}' <<<"$listed" | sort)
shown=$(run "$d" commands --json | jq -r '.commands[].group' | sort -u)
is "bare kaizian lists exactly the groups of the commands it shows" "$shown" "$listed_names"
undescribed=$(awk 'NF == 1 {print $1}' <<<"$listed")
is "every listed group has a description" "" "$undescribed"
for g in pkg channel update; do
  grep -qx "$g" <<<"$listed_names" && r=yes || r=no
  is "commands outside base/bin count ($g)" yes "$r"
done

out=$(run "$d" commands --check 2>&1); status=$?
is "commands --check passes on the tree" 0 "$status"
[[ $status == 0 ]] || echo "$out" | grep -v '^Command metadata check' >&2

# A description whose commands are all gone.
d2=$work/orphaned
install_tree "$d2"
rm "$d2"/tree/kaizian-geolocate "$d2"/usr-bin/kaizian-geolocate
out=$(run "$d2" commands --check 2>&1); status=$?
is "a description with no command fails the check" 1 "$status"
grep -q "Group description without commands: geolocate" <<<"$out" && r=yes || r=no
is "and names the group" yes "$r"
grep -q '^  geolocate ' <<<"$(run "$d2")" && r=listed || r=gone
is "and the group is no longer listed" gone "$r"

# A shown command in a group nothing describes.
printf '#!/bin/bash\n# kaizian:summary=A new thing\necho hi\n' >"$d2/tree/kaizian-brandnew-thing"
chmod +x "$d2/tree/kaizian-brandnew-thing"
ln -s "$d2/tree/kaizian-brandnew-thing" "$d2/usr-bin/kaizian-brandnew-thing"
out=$(run "$d2" commands --check 2>&1)
grep -q "Group without a description: brandnew" <<<"$out" && r=yes || r=no
is "a listed group without a description fails the check" yes "$r"

(( failures == 0 )) && echo "router-groups: all passed" || { echo "router-groups: $failures failed" >&2; exit 1; }
