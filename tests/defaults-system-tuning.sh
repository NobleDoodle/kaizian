#!/usr/bin/env bash
# The system tuning the image installs from the desktop tree (chroot/desktop.sh's
# desktop_system_tuning), run into a scratch root: zram is capped, plocate indexes the homes but
# not the snapshots, and the sleep hook kaizian-battery-status reads from is installed. Each
# installed path must have a package (debs/packages.map), or the package build fails.
# Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
ok() { echo "ok    $1"; }
fail() { echo "FAIL  $1" >&2; failures=$((failures + 1)); }
check() { local what=$1; shift; if "$@"; then ok "$what"; else fail "$what"; fi; } # <what> <command...>
# shellcheck disable=SC2053 # $2 is a glob
has() { [[ $1 == $2 ]]; } # <text> <glob>
work=$(mktemp -d -t kz-defaults.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
source "$REPO/tests/lib.sh"
test_home "$work"
root=$work/root

# The step itself, with every absolute destination moved under the scratch root.
(
    log() { :; }
    install() {
        local args=("$@") last=$(( $# - 1 ))
        args[last]=$root${args[last]}
        command install "${args[@]}"
    }
    # shellcheck source=../chroot/desktop.sh
    source "$REPO/chroot/desktop.sh"
    KAIZIAN=$REPO/base
    desktop_system_tuning
) || fail "desktop_system_tuning ran"

# zram: half of memory, at most 8 GiB, and nothing else writes a config that overrides it.
zram=$root/etc/systemd/zram-generator.conf.d/90-kaizian.conf
check "zram's drop-in is installed" test -f "$zram"
check "zram is capped at 8 GiB" grep -Eqs '^zram-size *= *min\(ram / 2, 8192\)$' "$zram"
# Debian's kernel has no lzo: an algorithm it lacks fails the device's setup.
check "zram uses an algorithm Debian's kernel has" \
    grep -Eqs '^compression-algorithm *= *(lz4|lz4hc|zstd|deflate)$' "$zram"
check "the image writes no uncapped zram config" \
    bash -c '! grep -Eq "zram-size *= *ram */ *2 *$" "$1"' _ "$REPO/chroot/system.sh"

# plocate: Debian's own binary, every subvolume mount indexed (btrfs subvolume mounts look like
# bind mounts, so Debian's default skips /home), the snapshots and their rescue clones not.
plocate=$root/etc/systemd/system/plocate-updatedb.service.d/10-kaizian.conf
check "plocate's drop-in is installed" test -f "$plocate"
exec_line=$(grep -E '^ExecStart=.+' "$plocate" 2>/dev/null)
check "plocate runs Debian's updatedb.plocate" has "$exec_line" 'ExecStart=/usr/sbin/updatedb.plocate *'
check "plocate indexes subvolume mounts" has "$exec_line" '*--prune-bind-mounts=no*'
check "plocate prunes /.snapshots" has "$exec_line" '*--add-prunepaths=*/.snapshots*'
check "plocate prunes /.rescue" has "$exec_line" '*--add-prunepaths=*/.rescue*'

# The sleep hook: installed where systemd runs them, executable, and its output is what
# kaizian-battery-status reads.
hook=$root/usr/lib/systemd/system-sleep/kaizian-sleep-stats
check "kaizian-sleep-stats is installed and executable" test -x "$hook"
run=$work/sleep-run state=$work/sleep-state ps=$work/power_supply
mkdir -p "$ps/BAT0" "$ps/AC" && echo Battery >"$ps/BAT0/type" && echo Mains >"$ps/AC/type"
echo 0 >"$ps/AC/online"; echo 50000000 >"$ps/BAT0/energy_full"
echo 100.0 >"$work/uptime"; echo 40000000 >"$ps/BAT0/energy_now"
env_hook=(env KAIZIAN_POWER_SUPPLY_PATH="$ps" KAIZIAN_SLEEP_RUN_DIR="$run" KAIZIAN_SLEEP_STATE_DIR="$state"
    KAIZIAN_UPTIME_PATH="$work/uptime" KAIZIAN_MEM_SLEEP_PATH=/nonexistent
    KAIZIAN_SUSPEND_STATS_PATH=/nonexistent KAIZIAN_CPUIDLE_PATH=/nonexistent
    KAIZIAN_PMC_DEBUG_PATH=/nonexistent KAIZIAN_AMD_PMC_DEBUG_PATH=/nonexistent)
"${env_hook[@]}" bash "$REPO/base/default/systemd/system-sleep/kaizian-sleep-stats" pre suspend
echo 3700.0 >"$work/uptime"; echo 39000000 >"$ps/BAT0/energy_now"
"${env_hook[@]}" bash "$REPO/base/default/systemd/system-sleep/kaizian-sleep-stats" post suspend
check "the hook records the last sleep" test -f "$run/last-sleep"
check "kaizian-battery-status reads the hook's folder" \
    grep -q 'KAIZIAN_SLEEP_RUN_DIR:-/run/kaizian' "$REPO/base/bin/kaizian-battery-status"

# The Shure MV7+ rule, at the path kaizian-audio-mv7plus names when it cannot open the device.
rule=$root/etc/udev/rules.d/62-shure-mv7plus.rules
check "the MV7+ udev rule is installed" test -f "$rule"
check "kaizian-audio-mv7plus names that path" grep -q '/etc/udev/rules.d/62-shure-mv7plus.rules' "$REPO/base/bin/kaizian-audio-mv7plus"
check "the rule gives the session's user the MV7+ hidraw device" grep -q 'idVendor}=="14ed".*TAG+="uaccess"' "$rule"

# Nautilus' "Send via LocalSend": installed where nautilus-python loads extensions, with
# nautilus-python itself, and handing the selection to kaizian-menu-share.
ext=$root/usr/share/nautilus-python/extensions/kaizian-localsend.py
check "the LocalSend Nautilus extension is installed" test -f "$ext"
check "nautilus-python is in the desktop's packages" grep -qE '^python3-nautilus( |$)' "$REPO/packages/kaizian-desktop.list"
mkdir -p "$work/bin" "$work/folder" "$work/gi/repository"
printf '#!/bin/sh
' >"$work/bin/kaizian-menu-share" && chmod +x "$work/bin/kaizian-menu-share"
printf 'def require_version(*a): pass
' >"$work/gi/__init__.py"
printf 'class GObject:
    class GObject: pass
class Gio: pass
class Nautilus:
    class MenuProvider: pass
' >"$work/gi/repository/__init__.py"
commands=$(PATH=$work/bin PYTHONPATH=$work "$(command -v python3)" -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("ext", sys.argv[1]); ext = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ext)
print(ext.share_command([sys.argv[2]])[1:], ext.share_command(["/a", "/b"])[1:], ext.share_command([]))
' "$REPO/base/default/nautilus-python/extensions/localsend.py" "$work/folder" 2>&1)
check "a folder is shared as a folder, files as files" test "$commands" = "['folder', '$work/folder'] ['file', '/a', '/b'] None"
check "the extension asks for the typelib Debian ships (Nautilus-4.0)" \
    grep -q 'require_version("Nautilus", "4.0")' "$REPO/base/default/nautilus-python/extensions/localsend.py"
for e in "$REPO"/base/default/nautilus-python/extensions/*.py; do
    check "only the LocalSend extension ships ($(basename "$e"))" has "$(basename "$e")" localsend.py
done

# Every path the step installs has a package.
mapfile -t paths < <(cd "$root" && find . -type f -printf '/%P\n' | sort)
unmapped=$(python3 -I - "$REPO" "${paths[@]}" <<'PY'
import sys
sys.path.insert(0, sys.argv[1] + "/debs")
import harvest
repo = sys.argv[1]
rules = harvest.read_rules(repo + "/debs/packages.map", "/usr/share/kaizian",
                           harvest.old_name(repo + "/compat/commands.list"))
for p in sys.argv[2:]:
    hit = next((a for a, rx, _ in rules if ":" not in a and rx.match(p)), None)
    if hit in (None, "-"):
        print(p)
PY
)
check "every installed path goes to a package" test -z "$unmapped"
[[ -z $unmapped ]] || printf '      no package: %s\n' $unmapped >&2

echo "defaults-system-tuning: $failures failure(s)"
(( failures == 0 ))
