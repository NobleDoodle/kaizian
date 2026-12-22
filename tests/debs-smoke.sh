#!/usr/bin/env bash
# Smoke test for out/debs: installs the packages in a clean Debian 13 container from today's
# trixie + trixie-backports (not the snapshot they were built on), then loads the plugin into
# a Hyprland nothing is connected to, opens a window so it draws a title bar, and unloads it again.
#   tests/debs-smoke.sh [dir]      (default out/debs; PODMAN: debs/lib.sh)
# Hyprland cannot allocate buffers with its headless backend alone, so it runs nested in a
# virtual KWin (sway and mutter in Debian 13 lack protocol versions aquamarine binds). That
# takes a GPU render node (/dev/dri/renderD*), the container's only device: no display, no input.
set -Eeuo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

if [[ ${1:-} != --inside ]]; then
    D=$(realpath "${1:-$REPO/out/debs}")
    compgen -G "$D/*.deb" >/dev/null || { echo "no packages in $D: run debs/build.sh" >&2; exit 1; }
    # shellcheck source=../debs/versions.env
    . "$REPO/debs/versions.env"
    die() { echo "debs-smoke: $*" >&2; exit 1; }
    # shellcheck source=../debs/lib.sh
    . "$REPO/debs/lib.sh"
    dev=(); for n in /dev/dri/renderD*; do [[ -e $n ]] && dev=(--device "$n") && break; done
    exec "${podman[@]}" run --rm --network host --memory=4g --memory-swap=4g "${dev[@]}" \
        -v "$D":/debs:ro -v "$REPO/tests/debs-smoke.sh":/smoke.sh:ro "$DEBIAN_IMAGE" bash /smoke.sh --inside
fi

export DEBIAN_FRONTEND=noninteractive
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/backports.list
apt-get update -qq
pass=0 fail=0
ok()    { echo "ok   $1"; pass=$((pass + 1)); }
bad()   { echo "FAIL $1"; fail=$((fail + 1)); }
check() { local l=$1; shift; if "$@"; then ok "$l"; else bad "$l"; fi; }
finish() { echo "smoke: $pass ok, $fail failed"; ((fail == 0)); exit; }

check "checksums match SHA256SUMS" bash -c 'cd /debs && sha256sum --quiet -c SHA256SUMS'
apt-get install -y -qq --no-install-recommends -t trixie-backports /debs/*.deb hyprland quickshell \
    xdg-desktop-portal-hyprland uwsm kwin-wayland dbus-daemon foot fonts-dejavu-core libgl1-mesa-dri >/tmp/apt.log 2>&1 ||
    { tail -20 /tmp/apt.log; bad "packages install"; finish; }
ok "packages install"
check "dpkg --audit is empty" test -z "$(dpkg --audit)"
check "apt-get check" apt-get check -qq
for d in /debs/*.deb; do
    check "$(dpkg-deb -f "$d" Package): version names no channel" bash -c '[[ ! $1 =~ dev|test|stable ]]' _ "$(dpkg-deb -f "$d" Version)"
done

if [[ -f $(echo /debs/kaizian-archive-keyring_*.deb) ]]; then
    k=/usr/share/keyrings/kaizian-archive-keyring.gpg
    check "keyring is a 0644 binary key" bash -c '[[ $(stat -c %a:%U "$1") == 644:root ]] && ! grep -q BEGIN "$1"' _ $k
fi
[[ -f $(echo /debs/kaizian-hyprbars_*.deb) ]] || finish

so=/usr/lib/x86_64-linux-gnu/hyprland/plugins/hyprbars.so
deb=$(echo /debs/kaizian-hyprbars_*.deb)
dep=", $(dpkg-deb -f "$deb" Depends),"
hypr=$(dpkg-query -W -f='${Version}' hyprland)
. /usr/lib/x86_64-linux-gnu/hyprland/debian-abi-helper
has() { [[ $dep == *", $1,"* ]]; }
check "Depends: hyprland (= $hypr)" has "hyprland (= $hypr)"
check "Depends: $HYPRLAND_ABI" has "$HYPRLAND_ABI"
check "ABI hash equals the installed Hyprland's" \
    grep -qF "\"$(dpkg-deb -f "$deb" Kaizian-Hyprland-ABI)\"" /usr/lib/x86_64-linux-gnu/hyprland/debian-abi-helper
check "libraries resolve" bash -c '! ldd "$1" | grep "not found"' _ $so
# The plugin must not bring a library version of its own into Hyprland's process. (Debian's
# Hyprland already holds several libhyprutils through its own libraries; that is not ours.)
adds_none() {
    local l
    l=$(comm -13 <(hyprlibs /usr/bin/Hyprland) <(hyprlibs $so))
    [[ -z $l ]] || { echo "     only the plugin loads: $l"; return 1; }
}
hyprlibs() { ldd "$1" | grep -oE 'lib(hypr[a-z]+|aquamarine)\.so\.[0-9]+' | sort -u; }
check "plugin adds no library version to Hyprland" adds_none

# Hyprland, as an ordinary user in its own runtime directory.
useradd -m smoke
for n in /dev/dri/renderD*; do [[ ! -e $n ]] || chmod 0666 "$n"; done
export XDG_RUNTIME_DIR=/tmp/rt; install -d -m 0700 -o smoke $XDG_RUNTIME_DIR
cat > /home/smoke/hyprland.conf <<'CONF'
monitor = , 1280x720@60, 0x0, 1
misc:disable_hyprland_logo = true
debug:disable_logs = false
debug:enable_stdout_logs = true
ecosystem:no_update_news = true
ecosystem:no_donation_nag = true
CONF
as() { runuser -u smoke -- env HOME=/home/smoke XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR "$@"; }
compgen -G "/dev/dri/renderD*" >/dev/null || { bad "a GPU render node"; finish; }
# Both binaries carry cap_sys_nice, which the container refuses to run; a copy does not.
install -D -t /opt/nocap /usr/bin/kwin_wayland /usr/bin/Hyprland
as env LC_ALL=C.UTF-8 dbus-run-session -- \
    /opt/nocap/kwin_wayland --virtual --width 1280 --height 720 --no-lockscreen --no-global-shortcuts --socket wayland-host >/tmp/host.log 2>&1 &
socket() { find $XDG_RUNTIME_DIR -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | grep -vxF "${1:-}" | head -1; }
host=""; for _ in {1..20}; do host=$(socket) && [[ -n $host ]] && break; sleep 0.5; done
[[ -n $host ]] || { bad "the outer compositor starts"; tail -20 /tmp/host.log; finish; }
as env WAYLAND_DISPLAY="$host" /opt/nocap/Hyprland -c /home/smoke/hyprland.conf >/tmp/hypr.log 2>&1 &
sig=""
for _ in {1..40}; do
    sig=$(ls $XDG_RUNTIME_DIR/hypr 2>/dev/null | head -1) || true
    [[ -n $sig ]] && as hyprctl -i "$sig" version >/dev/null 2>&1 && break
    sleep 0.5
done
ctl() { as timeout 10 hyprctl -i "$sig" "$@" 2>&1; }
if ! ctl version | grep -q '^Hyprland '; then
    bad "Hyprland starts"; tail -40 /tmp/hypr.log; finish
fi
ok "Hyprland starts ($(ctl version | head -1 | cut -c1-40))"
listed() { ctl plugin list | grep -qi hyprbars; }
window() {      # a mapped foot window, and the compositor still answering
    local i
    for i in {1..20}; do ctl clients | grep -q 'class: foot' && return 0; sleep 0.5; done
    return 1
}
r=$(ctl plugin load $so); check "plugin load: $r" test "$r" = ok
check "plugin list shows hyprbars" listed
wl=$(socket "$host")
as env WAYLAND_DISPLAY="$wl" LC_ALL=C.UTF-8 foot sleep 60 >/tmp/foot.log 2>&1 &
check "a window opens with the plugin loaded" window
sleep 2
check "the title bar decorates it" bash -c '[[ $1 == *Hyprbar* ]]' _ "$(ctl decorations class:foot)"
r=$(ctl plugin unload $so); check "plugin unload: $r" test "$r" = ok
check "plugin list no longer shows it" bash -c '[[ ${1,,} != *hyprbars* ]]' _ "$(ctl plugin list)"
sleep 1
check "Hyprland still runs, window included" window
((fail == 0)) || tail -40 /tmp/hypr.log
finish
