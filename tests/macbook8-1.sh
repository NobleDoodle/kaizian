#!/usr/bin/env bash
# The MacBook8,1 support, without a MacBook8,1: every piece against a fake DMI product name, fake
# sysfs trees and a fake modprobe, on the model and on another machine (where nothing may change).
#   - the dw_dmac_pci guard (modprobe.d install rule), in every POSIX shell found here;
#   - the system-sleep hook (applespi, the SPI controller, the Wi-Fi driver);
#   - the detectors kaizian-hw-macbook8-1 and kaizian-hw-facetimehd;
#   - kaizian-apply-macbook8-1, the speaker driver's pre-build step and options;
#   - kaizian-install-camera-facetimehd and the camera's hibernation guard. With
#     KZ_TEST_NETWORK=1 the camera's firmware really comes from Apple's update (about 18 MB).
# What only the machine itself can show is in kaizian_assets/macbook8-1-report.md. Exits 1 on a
# finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; echo "      expected: $2" >&2; echo "      got:      $3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-macbook8-1.XXXXXX); trap 'rm -rf "$work"' EXIT
# shellcheck source=lib.sh
. "$REPO/tests/lib.sh"; test_home "$work"

echo "MacBook8,1" >"$work/dmi-mb81"
echo "Latitude 7490" >"$work/dmi-other"
# PCI trees with the FaceTime HD camera, and with only the Broadcom Wi-Fi.
mkdir -p "$work/pci-cam/0000:02:00.0" "$work/pci-nocam/0000:02:00.0"
echo 0x14e4 >"$work/pci-cam/0000:02:00.0/vendor"; echo 0x1570 >"$work/pci-cam/0000:02:00.0/device"
echo 0x14e4 >"$work/pci-nocam/0000:02:00.0/vendor"; echo 0x43a3 >"$work/pci-nocam/0000:02:00.0/device"

# A modprobe that records its arguments, one call a line, and loads applespi into the fake
# input list (as the real driver registers "Apple SPI Keyboard") unless told it never comes.
mkdir -p "$work/bin"
cat >"$work/bin/modprobe" <<'EOF'
#!/bin/sh
echo "$*" >>"$KZ_TEST_LOG"
if [ "$*" = applespi ] && [ -z "${KZ_TEST_DEAD_KEYBOARD:-}" ]; then
  echo 'N: Name="Apple SPI Keyboard"' >>"$KZ_TEST_INPUT"
fi
exit 0
EOF
chmod +x "$work/bin/modprobe"
export KZ_TEST_LOG=$work/modprobe.log KZ_TEST_INPUT=$work/input
calls() { if [[ -s $KZ_TEST_LOG ]]; then paste -sd'|' "$KZ_TEST_LOG"; fi; }

# ---- the dw_dmac_pci guard -----------------------------------------------------------------
guard=$REPO/base/default/macbook8-1/dw-dmac-pci-guard
# The guard sets its own PATH to the system's folders; the copy under test has only the fake
# modprobe's folder there, so nothing can reach this machine's real modprobe.
grep -q '^PATH=/usr/sbin:/usr/bin:/sbin:/bin$' "$guard" && r=yes || r=no
is "the guard sets its own PATH (udev and the initramfs give it none to rely on)" yes "$r"
sed "s|^PATH=.*|PATH=$work/bin|" "$guard" >"$work/guard"
shells=()
for s in sh dash busybox bash; do command -v "$s" >/dev/null && shells+=("$s"); done
# guard_run <shell> <dmi file> [args] -> exit status; modprobe calls in the log, kernel log in kmsg
guard_run() {
  local s=$1 dmi=$2; shift 2
  local run_sh=("$s"); [[ $s == busybox ]] && run_sh=(busybox sh)
  : >"$KZ_TEST_LOG"; : >"$work/kmsg"
  KAIZIAN_DMI_PRODUCT_NAME=$dmi KAIZIAN_KMSG=$work/kmsg "${run_sh[@]}" "$work/guard" "$@" >/dev/null 2>&1
  echo "exit $?"
}
for s in "${shells[@]}"; do
  out=$(guard_run "$s" "$work/dmi-other" quirk=1)
  is "guard ($s): another machine loads dw_dmac_pci as modprobe would" "--ignore-install dw_dmac_pci quirk=1" "$(calls)"
  is "guard ($s): another machine, exit 0" "exit 0" "$out"
  is "guard ($s): another machine, nothing in the kernel log" "" "$(cat "$work/kmsg")"
  out=$(guard_run "$s" "$work/dmi-mb81" quirk=1)
  is "guard ($s): a MacBook8,1 does not load it" "" "$(calls)"
  is "guard ($s): a MacBook8,1, exit 0 (nothing for udev to report)" "exit 0" "$out"
  [[ $(cat "$work/kmsg") == "kaizian: dw_dmac_pci not loaded"* ]] && r=yes || r=no
  is "guard ($s): a MacBook8,1 says so in the kernel log" yes "$r"
  guard_run "$s" "$work/no-such-file" >/dev/null
  is "guard ($s): no DMI (a VM, a container) loads it" "--ignore-install dw_dmac_pci" "$(calls)"
done
((${#shells[@]})) || is "a POSIX shell to run the guard in" yes no
grep -qx 'install dw_dmac_pci /usr/lib/kaizian/macbook8-1/dw-dmac-pci-guard $CMDLINE_OPTS' \
  "$REPO/base/default/macbook8-1/modprobe.conf" && r=yes || r=no
is "the modprobe rule runs the guard with the module's options" yes "$r"
# The guard has nothing but the initramfs's shell: no command of Kaizian's, no bash.
[[ $(head -n1 "$guard") == '#!/bin/sh' ]] && ! grep -qE '(^|[ ;|&])kaizian-|\[\[' < <(grep -v '^[[:space:]]*#' "$guard") && r=yes || r=no
is "the guard is plain sh without Kaizian commands" yes "$r"

# ---- the system-sleep hook -----------------------------------------------------------------
hook=$REPO/base/default/systemd/system-sleep/kaizian-macbook8-1
# sleep_case <dmi> <driver bound: yes|no> <pre|post> <action> -> modprobe calls|SPI writes|exit
sleep_case() {
  local m=$work/sleep-$RANDOM
  mkdir -p "$m/pci/0000:00:15.4" "$m/drivers/pxa2xx_spi_pci"
  : >"$m/drivers/pxa2xx_spi_pci/bind"; : >"$m/drivers/pxa2xx_spi_pci/unbind"
  [[ $2 == yes ]] && ln -s "$m/drivers/pxa2xx_spi_pci" "$m/pci/0000:00:15.4/driver"
  : >"$KZ_TEST_LOG"; : >"$KZ_TEST_INPUT"
  PATH=$work/bin:$PATH KAIZIAN_DMI_PRODUCT_NAME=$work/$1 KAIZIAN_MB81_PCI_DEVICES=$m/pci \
    KAIZIAN_MB81_PCI_DRIVERS=$m/drivers KAIZIAN_MB81_INPUT_DEVICES=$KZ_TEST_INPUT KAIZIAN_MB81_PAUSE=0 \
    bash "$hook" "$3" "$4" >"$m/out" 2>&1
  local rc=$?
  echo "$(calls)|unbind:$(cat "$m/drivers/pxa2xx_spi_pci/unbind")|bind:$(cat "$m/drivers/pxa2xx_spi_pci/bind")|exit $rc"
}
is "sleep: another machine is left alone" "|unbind:|bind:|exit 0" "$(sleep_case dmi-other yes pre suspend)"
is "sleep: another machine is left alone after the wake" "|unbind:|bind:|exit 0" "$(sleep_case dmi-other no post hibernate)"
is "sleep: before a suspend, applespi out and the SPI controller unbound" \
  "-r applespi|unbind:0000:00:15.4|bind:|exit 0" "$(sleep_case dmi-mb81 yes pre suspend)"
is "sleep: before a hibernation, the Wi-Fi driver out too" \
  "-r applespi|-r brcmfmac_wcc brcmfmac|unbind:0000:00:15.4|bind:|exit 0" "$(sleep_case dmi-mb81 yes pre hibernate)"
is "sleep: suspend-then-hibernate counts as a hibernation" \
  "-r applespi|-r brcmfmac_wcc brcmfmac|unbind:0000:00:15.4|bind:|exit 0" "$(sleep_case dmi-mb81 yes pre suspend-then-hibernate)"
is "sleep: after a suspend, the controller rebound and applespi back" \
  "applespi|unbind:|bind:0000:00:15.4|exit 0" "$(sleep_case dmi-mb81 no post suspend)"
is "sleep: after a hibernation, the Wi-Fi driver back too" \
  "applespi|brcmfmac|unbind:|bind:0000:00:15.4|exit 0" "$(sleep_case dmi-mb81 no post hibernate)"
is "sleep: a controller still bound is not bound again" \
  "applespi|unbind:|bind:|exit 0" "$(sleep_case dmi-mb81 yes post suspend)"
r=$(KZ_TEST_DEAD_KEYBOARD=1 sleep_case dmi-mb81 no post suspend)
is "sleep: a keyboard that does not come back: three attempts, and the wake still succeeds" \
  "applespi|-r applespi|applespi|-r applespi|applespi|-r applespi|unbind:|bind:0000:00:15.4|exit 0" "$r"
is "sleep: an unknown step does nothing" "|unbind:|bind:|exit 0" "$(sleep_case dmi-mb81 yes nonsense suspend)"

# ---- kaizian-apply-macbook8-1 ------------------------------------------------------------------
# Stubs for what it reaches outside its own files: systemctl, dpkg-query, kaizian-pkg-add, sudo,
# whether hibernation is available, the live session, and the seats (none signed in).
stubs=$work/stubs; mkdir -p "$stubs"
for c in systemctl kaizian-pkg-add; do
  printf '#!/bin/sh\necho "%s $*" >>"$KZ_TEST_LOG"\nexit "${KZ_TEST_%s_EXIT:-0}"\n' "$c" "$(tr a-z- A-Z_ <<<"$c")" >"$stubs/$c"
done
printf '#!/bin/sh\n[ -n "${KZ_TEST_INSTALLED:-}" ] && printf "ii "\nexit 0\n' >"$stubs/dpkg-query"
printf '#!/bin/sh\nexec "$@"\n' >"$stubs/sudo"
printf '#!/bin/sh\nexit "${KZ_TEST_HIBERNATION:-1}"\n' >"$stubs/kaizian-hibernation-available"
printf '#!/bin/sh\nexit 1\n' >"$stubs/kaizian-live-session"
printf '#!/bin/sh\nexit 0\n' >"$stubs/loginctl"
chmod +x "$stubs"/*
# apply <machine> <dmi> [args]: runs it on that machine's scratch /etc; prints the exit status.
apply() {
  local m=$work/apply-$1; shift
  local dmi=$1; shift
  mkdir -p "$m"
  : >"$KZ_TEST_LOG"
  PATH=$stubs:$REPO/base/bin:/usr/bin:/bin KAIZIAN_DMI_PRODUCT_NAME=$work/$dmi \
    KAIZIAN_SLEEP_CONFIG_DIR=$m/sleep.conf.d KAIZIAN_LOGIND_CONFIG_DIR=$m/logind.conf.d \
    KAIZIAN_BOOT_CMDLINE_DIR=$m/cmdline.d bash "$REPO/base/bin/kaizian-apply-macbook8-1" "$@" >"$m/out" 2>&1
  echo "exit $?"
}
settings() { # <machine>: its files, comments dropped, one line
  local m=$work/apply-$1 f
  for f in "$m"/sleep.conf.d/* "$m"/logind.conf.d/* "$m"/cmdline.d/*; do
    [[ -f $f ]] && echo "${f#"$m"/}:$(grep -v '^#' "$f" | paste -sd' ')"
  done | paste -sd'|'
}
is "apply: another machine, exit 0" "exit 0" "$(apply other dmi-other)"
is "apply: another machine gets no file" "" "$(settings other)"
is "apply: another machine, nothing enabled or installed" "" "$(calls)"
is "apply --speakers: another machine installs nothing" "exit 0" "$(apply other dmi-other --speakers)"
is "apply --speakers: another machine, no call" "" "$(calls)"

is "apply: a MacBook8,1, exit 0" "exit 0" "$(apply mb dmi-mb81)"
is "apply: s2idle and power-off hibernation, no lid change before hibernation is set up" \
  "sleep.conf.d/kaizian-macbook8-1.conf:[Sleep] MemorySleepMode=s2idle HibernateMode=shutdown" "$(settings mb)"
is "apply: the speaker installer's timer is enabled" "systemctl enable kaizian-macbook8-1-speakers.timer" "$(calls)"
before=$(stat -c %Y.%i "$work/apply-mb/sleep.conf.d/kaizian-macbook8-1.conf")
KZ_TEST_INSTALLED=1 apply mb dmi-mb81 >/dev/null
is "apply: a second run leaves the same file alone" "$before" "$(stat -c %Y.%i "$work/apply-mb/sleep.conf.d/kaizian-macbook8-1.conf")"
is "apply: the speaker driver already in, no timer" "" "$(calls)"

mkdir -p "$work/apply-mb/cmdline.d"; echo "resume=/dev/mapper/root resume_offset=533760" >"$work/apply-mb/cmdline.d/resume.conf"
KZ_TEST_HIBERNATION=0 apply mb dmi-mb81 >/dev/null
is "apply: hibernation set up: two hours to hibernation, the lid on battery, the ACPI alarm" \
  "sleep.conf.d/kaizian-macbook8-1.conf:[Sleep] MemorySleepMode=s2idle HibernateMode=shutdown HibernateDelaySec=2h|logind.conf.d/40-kaizian-macbook8-1.conf:[Login] HandleLidSwitch=suspend-then-hibernate|cmdline.d/resume.conf:resume=/dev/mapper/root resume_offset=533760|cmdline.d/rtc-alarm.conf:rtc_cmos.use_acpi_alarm=1" \
  "$(settings mb)"
rm "$work/apply-mb/cmdline.d/resume.conf" "$work/apply-mb/cmdline.d/rtc-alarm.conf"
apply mb dmi-mb81 >/dev/null
is "apply: hibernation removed: the lid and the delay go back" \
  "sleep.conf.d/kaizian-macbook8-1.conf:[Sleep] MemorySleepMode=s2idle HibernateMode=shutdown" "$(settings mb)"
cp -R "$work/apply-mb" "$work/apply-moved"
apply moved dmi-other >/dev/null
is "apply: a disk moved out of a MacBook8,1 loses the MacBook's settings" "" "$(settings moved)"

is "apply --speakers: installs the driver" "exit 0" "$(apply mb dmi-mb81 --speakers)"
is "apply --speakers: through kaizian-pkg-add, then the timer goes off" \
  "kaizian-pkg-add kaizian-macbook8-1-speakers-dkms|systemctl disable --now kaizian-macbook8-1-speakers.timer" "$(calls)"
is "apply --speakers: offline, it fails for the timer to retry" "exit 1" "$(KZ_TEST_KAIZIAN_PKG_ADD_EXIT=100 apply mb dmi-mb81 --speakers)"
is "apply --speakers: offline, the timer stays" "kaizian-pkg-add kaizian-macbook8-1-speakers-dkms" "$(calls)"
is "apply: a wrong argument" "exit 2" "$(apply mb dmi-mb81 --nonsense)"
for f in chroot/machine.sh debs/recipes/kaizian-desktop/debian/postinst.in base/bin/kaizian-hibernation-setup base/bin/kaizian-hibernation-remove; do
  grep -q '^ *kaizian-apply-macbook8-1 ' "$REPO/$f" && r=yes || r=no
  is "$f runs kaizian-apply-macbook8-1" yes "$r"
done
machine=$REPO/chroot/machine.sh
(( $(grep -n -m1 'kaizian-apply-macbook8-1' "$machine" | cut -d: -f1) < $(grep -n -m1 'update-initramfs' "$machine" | cut -d: -f1) )) && r=yes || r=no
is "machine.sh applies it before the boot images are built" yes "$r"

# ---- the speaker driver's pre-build step and options -------------------------------------------
speak=$REPO/debs/recipes/kaizian-macbook8-1-speakers-dkms/src
# A linux-source-6.12 tarball as small as it can be: patch_cirrus.c holds exactly the lines the
# patch's hunks expect (the rest is filler), the headers anything.
# fake_source <tarball> [break]: "break" changes a line the patch needs.
fake_source() {
  local d=$work/linux-src-$RANDOM/linux-source-6.12/sound/pci/hda
  mkdir -p "$d"
  python3 -I - "$speak/mb81-speakers.patch" "$d/patch_cirrus.c" "${2:-}" <<'PY2'
import re, sys
patch, out, brk = sys.argv[1], sys.argv[2], sys.argv[3]
lines, n = [], 0
for raw in open(patch, encoding="utf-8").read().split("\n@@ ")[1:]:
    head, *body = raw.split("\n")
    start = int(re.match(r"-(\d+)", head).group(1))
    while len(lines) < start - 1:
        lines.append(f"/* filler {len(lines)} */")
    for l in body:
        if l.startswith((" ", "-")) or l == "":
            lines.append(l[1:] if l else "")
        elif not l.startswith("+"):
            break
if brk:
    lines = [l.replace("cs_parse_auto_config", "cs_parse_config") for l in lines]
open(out, "w").write("\n".join(lines) + "\n")
PY2
  for h in hda_local.h hda_generic.h hda_auto_parser.h hda_jack.h hda_beep.h; do echo "/* $h */" >"$d/$h"; done
  tar -C "${d%/sound/pci/hda}/.." -cJf "$1" linux-source-6.12
}
fake_source "$work/source.tar.xz"
fake_source "$work/source-other.tar.xz" break
mkdir -p "$work/dpkg"
cat >"$work/dpkg/dpkg-query" <<'EOF'
#!/bin/sh
for a; do p=$a; done
case $p in
  linux-source-6.12) [ -n "$KZ_TEST_SOURCE" ] && printf %s "$KZ_TEST_SOURCE" ;;
  linux-image-*-unsigned) exit 1 ;;
  linux-image-*) [ -n "$KZ_TEST_IMAGE" ] && printf %s "$KZ_TEST_IMAGE" ;;
esac
exit 0
EOF
chmod +x "$work/dpkg/dpkg-query"
# prepare_case <kernel> <image version> <source version> <tarball> -> exit status, last line of
# its output; the build folder is left in $work/build-last.
prepare_case() {
  local b=$work/build-last
  rm -rf "$b"; mkdir -p "$b"; cp "$speak/mb81-speakers.patch" "$b/"
  (cd "$b" && PATH=$work/dpkg:$PATH KZ_TEST_IMAGE=$2 KZ_TEST_SOURCE=$3 KAIZIAN_LINUX_SOURCE=$4 \
    bash "$speak/prepare" "$1" >"$b/.out" 2>&1; echo "exit $?|$(tail -n1 "$b/.out")")
}
r=$(prepare_case 6.12.107+deb13-amd64 6.12.107-1 6.12.107-1 "$work/source.tar.xz")
is "prepare: the source of the running kernel, patched" "exit 0|kaizian-macbook8-1-speakers: patched patch_cirrus.c of linux-source-6.12 6.12.107-1 for 6.12.107+deb13-amd64" "$r"
grep -q 'mb81_spk_prepare' "$work/build-last/patch_cirrus.c" && [[ -s $work/build-last/hda_beep.h ]] && r=yes || r=no
is "prepare: patch_cirrus.c has the speaker PCM, the headers are beside it" yes "$r"
r=$(prepare_case 6.12.107+deb13-amd64 6.12.108-1 6.12.107-1 "$work/source.tar.xz")
[[ $r == "exit 1|"*"(6.12.107-1) is not the source of the kernel 6.12.107+deb13-amd64 (6.12.108-1)"* ]] && r=yes || r=no
is "prepare: refuses a linux-source of another version than the kernel" yes "$r"
r=$(prepare_case 6.12.107+deb13-amd64 "" 6.12.107-1 "$work/source.tar.xz")
[[ $r == "exit 1|"*"(not installed)"* ]] && r=yes || r=no
is "prepare: refuses a kernel whose package it cannot find" yes "$r"
r=$(prepare_case 6.16.3+deb13-amd64 6.16.3-1 6.16.3-1 "$work/source.tar.xz")
[[ $r == "exit 1|"*"for Debian's 6.12 kernels, not 6.16.3+deb13-amd64" ]] && r=yes || r=no
is "prepare: refuses a kernel after 6.12" yes "$r"
r=$(prepare_case 6.12.107+deb13-amd64 6.12.107-1 6.12.107-1 "$work/source-other.tar.xz")
[[ $r == "exit 1|"*"does not apply"* ]] && r=yes || r=no
is "prepare: refuses a driver the patch does not apply to" yes "$r"
grep -q 'mb81' "$work/build-last/patch_cirrus.c" && r=yes || r=no
is "prepare: and leaves that driver unpatched" no "$r"
r=$(prepare_case 6.12.107+deb13-amd64 6.12.107-1 6.12.107-1 "$work/none.tar.xz")
[[ $r == "exit 1|"*"is missing: install linux-source-6.12" ]] && r=yes || r=no
is "prepare: no linux-source" yes "$r"
grep -q "^BUILD_EXCLUSIVE_KERNEL=\"^6\\\\.12\\\\.\"$" "$REPO/debs/recipes/kaizian-macbook8-1-speakers-dkms/debian/kaizian-macbook8-1-speakers-dkms.dkms" && r=yes || r=no
is "dkms.conf: DKMS leaves kernels after 6.12 alone" yes "$r"

# options <dmi> <pci tree> -> exit status|the options line
hda() { mkdir -p "$1/$2"; echo "$3" >"$1/$2/class"; }
hda "$work/pci-mb" 0000:00:00.0 0x060000
hda "$work/pci-mb" 0000:00:03.0 0x040300
hda "$work/pci-mb" 0000:00:1b.0 0x040300
hda "$work/pci-mb" 0000:00:1f.0 0x060100
hda "$work/pci-nohda" 0000:00:03.0 0x040300
options() {
  rm -f "$work/speakers.conf"
  KAIZIAN_DMI_PRODUCT_NAME=$work/$1 KAIZIAN_PCI_DEVICES_PATH=$work/$2 sh "$speak/write-options" "$work/speakers.conf" >/dev/null 2>&1
  echo "exit $?|$(grep -s '^options' "$work/speakers.conf")"
}
is "options: the CS4208's controller attaches without a reset, the HDMI audio before it keeps the defaults" \
  "exit 0|options snd_hda_intel single_cmd=1 power_save=0 probe_only=0,2 probe_mask=-1,0x101" "$(options dmi-mb81 pci-mb)"
grep -q 'Controllers in PCI order: 0000:00:03.0 0000:00:1b.0$' "$work/speakers.conf" && r=yes || r=no
is "options: the file names the controllers in order" yes "$r"
is "options: another machine gets none" "exit 0|" "$(options dmi-other pci-mb)"
is "options: no controller at 00:1b.0, none written, and it says so" "exit 1|" "$(options dmi-mb81 pci-nohda)"
grep -q 'node.description *= "MacBook Speakers"' "$speak/51-kaizian-macbook8-1-speakers.conf" &&
  grep -q 'alsa.name = "CS4208 Speaker"' "$speak/51-kaizian-macbook8-1-speakers.conf" && r=yes || r=no
is "WirePlumber: the speaker PCM is the node MacBook Speakers" yes "$r"
grep -q 'ln -sfn "$rule" "$link"' "$REPO/debs/recipes/kaizian-macbook8-1-speakers-dkms/debian/postinst" &&
  grep -q 'if macbook81; then' "$REPO/debs/recipes/kaizian-macbook8-1-speakers-dkms/debian/postinst" && r=yes || r=no
is "postinst: the WirePlumber rule is linked in on the model alone" yes "$r"

# ---- the FaceTime HD camera ---------------------------------------------------------------------
# camera <machine> <dmi> <pci> [args]: the installer on a scratch system (firmware, modprobe.d and
# unit folders, a video4linux class whose node facetimehd drives once modprobe loads it).
cam_stubs=$work/cam-stubs; mkdir -p "$cam_stubs"
cp "$stubs/sudo" "$stubs/systemctl" "$stubs/kaizian-pkg-add" "$cam_stubs/"
cat >"$cam_stubs/modprobe" <<'EOF'
#!/bin/sh
echo "modprobe $*" >>"$KZ_TEST_LOG"
if [ "$*" = facetimehd ] && [ -z "${KZ_TEST_NO_CAMERA:-}" ]; then
  mkdir -p "$KZ_TEST_V4L/video0/device" "$KZ_TEST_V4L/drivers/facetimehd"
  ln -sfn "$KZ_TEST_V4L/drivers/facetimehd" "$KZ_TEST_V4L/video0/device/driver"
fi
exit 0
EOF
printf '#!/bin/sh\n[ -e "$KZ_TEST_PKG" ] && printf "ii "\nexit 0\n' >"$cam_stubs/dpkg-query"
chmod +x "$cam_stubs"/*
camera() {
  local m=$work/cam-$1 dmi=$2 pcis=$3; shift 3
  mkdir -p "$m/v4l"
  : >"$KZ_TEST_LOG"
  PATH=$cam_stubs:$REPO/base/bin:/usr/bin:/bin KZ_TEST_V4L=$m/v4l KZ_TEST_PKG=$m/pkg-installed \
    KAIZIAN_DMI_PRODUCT_NAME=$work/$dmi KAIZIAN_PCI_DEVICES_PATH=$work/$pcis \
    KAIZIAN_FACETIMEHD_FIRMWARE_DIR=$m/firmware KAIZIAN_MODPROBE_DIR=$m/modprobe.d \
    KAIZIAN_SYSTEMD_SYSTEM_DIR=$m/units KAIZIAN_V4L_CLASS_PATH=$m/v4l KAIZIAN_FACETIMEHD_PAUSE=0 \
    KAIZIAN_KERNEL_RELEASE=${KZ_TEST_KERNEL:-6.12.122+deb13-amd64} \
    bash "$REPO/base/bin/kaizian-install-camera-facetimehd" "$@" >"$m/out" 2>&1
  echo "exit $?"
}
is "camera: refused on another machine" "exit 1" "$(camera other dmi-other pci-cam)"
is "camera: refused on a kernel the driver is not built for" "exit 1" "$(KZ_TEST_KERNEL=7.3.4+deb13-amd64 camera kernel7 dmi-mb81 pci-cam)"
is "camera: says which kernel" yes "$(grep -q "this one is 7.3.4" "$work/cam-kernel7/out" && echo yes || echo no)"
grep -q 'MacBook8,1) alone' "$work/cam-other/out" && [[ ! -e $work/cam-other/firmware && -z $(calls) ]] && r=yes || r=no
is "camera: another machine, nothing downloaded, written or installed" yes "$r"
is "camera: refused without the camera" "exit 1" "$(camera nocam dmi-mb81 pci-nocam)"
is "camera: --check, not set up" "exit 1" "$(camera mb dmi-mb81 pci-cam --check)"
is "camera: a wrong argument" "exit 2" "$(camera mb dmi-mb81 pci-cam --nonsense)"
# fake_update <file> <KiB of each stream>: an "update" with other bytes where Apple's driver chunks
# are. A stream shorter than its range ends in zero padding, which xz reads as stream padding
# (both ranges are a multiple of four bytes long); a longer one is cut off.
fake_update() {
  local r
  truncate -s 708000000 "$1"
  for r in 699186570-703316225 703316242-707986973; do
    head -c "$(($2 * 1024))" /dev/urandom | xz -0 >"$work/stream.xz"
    dd if="$work/stream.xz" of="$1" bs=1M seek="${r%-*}" oflag=seek_bytes conv=notrunc status=none
  done
}
fake_update "$work/cut.dmg" 5000
r=$(KAIZIAN_FACETIMEHD_UPDATE_URL=file://$work/cut.dmg camera cut dmi-mb81 pci-cam)
is "camera: a range that is not a whole xz stream is refused" \
  "exit 1|kaizian-install-camera-facetimehd: Apple's update did not decode: the update or its layout changed" "$r|$(tail -n1 "$work/cam-cut/out")"
fake_update "$work/other.dmg" 600
r=$(KAIZIAN_FACETIMEHD_UPDATE_URL=file://$work/other.dmg camera fake dmi-mb81 pci-cam)
is "camera: a driver that is not Apple's 10.12.6 one is refused" "exit 1|kaizian-install-camera-facetimehd: Apple's camera driver is not the expected one (checksum)" \
  "$r|$(tail -n1 "$work/cam-fake/out")"
[[ ! -e $work/cam-fake/firmware && ! -e $work/cam-fake/modprobe.d && -z $(calls) ]] && r=yes || r=no
is "camera: and nothing is written or installed" yes "$r"
rm -f "$work/cut.dmg" "$work/other.dmg"
if [[ ${KZ_TEST_NETWORK:-} == 1 ]]; then
  r=$(camera net dmi-mb81 pci-cam)
  is "camera (network): set up from Apple's update" "exit 0" "$r"
  [[ $r == "exit 0" ]] || sed 's/^/      /' "$work/cam-net/out" >&2
  (cd "$work/cam-net/firmware" 2>/dev/null && sha256sum firmware.bin 1675_01XX.dat | cut -c1-64 | paste -sd' ') >"$work/sums"
  is "camera (network): firmware 5.60.0 and the MacBook8,1's sensor file" \
    "240ef2e991f1d089d8228ce11d92b66bfa4b3d7289ec4fee228b64a713024330 b7a38aef2755721bb28c92d84a15654b17e9fb3b0a0f088a384a981fc8fe16d6" "$(cat "$work/sums")"
  is "camera (network): all eleven sensor files" 11 "$(find "$work/cam-net/firmware" -name '*_01XX.dat' | wc -l)"
  is "camera (network): bdc_pci kept out, the driver installed and loaded" \
    "kaizian-pkg-add kaizian-facetimehd-dkms|systemctl daemon-reload|modprobe -r bdc_pci|modprobe facetimehd" "$(calls)"
  grep -qx 'blacklist bdc_pci' "$work/cam-net/modprobe.d/kaizian-facetimehd.conf" && r=yes || r=no
  is "camera (network): the blacklist" yes "$r"
  is "camera (network): the hibernation guard on the three hibernating units" 3 \
    "$(grep -l 'kaizian-system-sleep-facetimehd pre' "$work"/cam-net/units/systemd-*.service.d/20-kaizian-facetimehd.conf | wc -l)"
  touch "$work/cam-net/pkg-installed"
  is "camera (network): --check, set up" "exit 0" "$(camera net dmi-mb81 pci-cam --check)"
  is "camera (network): a second run downloads nothing" "exit 0" "$(camera net dmi-mb81 pci-cam)"
  grep -q 'already in place' "$work/cam-net/out" && r=yes || r=no
  is "camera (network): it says the firmware is in place" yes "$r"
else
  echo "skip  the camera's firmware from Apple's update (KZ_TEST_NETWORK=1 runs it)"
fi

# The hibernation guard: refuses while an app holds the camera, brings back only what it unloaded.
fthd_sleep() { # <machine> <module loaded: yes|no> <modprobe -r fails: yes|no> <step>
  local m=$work/fs-$1
  mkdir -p "$m/run" "$m/proc/42/fd"
  [[ $2 == yes ]] && mkdir -p "$m/module" || rm -rf "$m/module"
  echo cheese >"$m/proc/42/comm"; ln -sfn /dev/video0 "$m/proc/42/fd/7"
  printf '#!/bin/sh\necho "modprobe $*" >>"$KZ_TEST_LOG"\n[ "$1" = -r ] && [ "%s" = yes ] && exit 1\nexit 0\n' "$3" >"$m/modprobe"
  chmod +x "$m/modprobe"
  : >"$KZ_TEST_LOG"
  PATH=$m:$stubs:$REPO/base/bin:/usr/bin:/bin KAIZIAN_FACETIMEHD_MODULE=$m/module KAIZIAN_FACETIMEHD_PROC=$m/proc \
    KAIZIAN_FACETIMEHD_PCI=$work/pci-cam KAIZIAN_FACETIMEHD_RUN=$m/run KAIZIAN_FACETIMEHD_PROBE_WAIT=0 \
    bash "$REPO/base/bin/kaizian-system-sleep-facetimehd" "$4" >"$m/out" 2>&1
  echo "exit $?|$(calls)"
}
is "camera sleep: no driver loaded, nothing to do" "exit 0|" "$(fthd_sleep a no no pre)"
is "camera sleep: nothing unloaded, nothing loaded after" "exit 0|" "$(fthd_sleep a no no post)"
is "camera sleep: the driver goes out before hibernating" "exit 0|modprobe -r facetimehd" "$(fthd_sleep b yes no pre)"
is "camera sleep: and comes back after" "exit 0|modprobe facetimehd" "$(fthd_sleep b yes no post)"
is "camera sleep: the camera in use cancels the hibernation" "exit 1|modprobe -r facetimehd" "$(fthd_sleep c yes yes pre)"
grep -q 'in use by cheese' "$work/fs-c/out" && r=yes || r=no
is "camera sleep: and names the app" yes "$r"

# ---- detectors ---------------------------------------------------------------------------------
KAIZIAN_DMI_PRODUCT_NAME=$work/dmi-mb81 bash "$REPO/base/bin/kaizian-hw-macbook8-1" && r=yes || r=no
is "kaizian-hw-macbook8-1 on the model" yes "$r"
echo "MacBook8,10" >"$work/dmi-near"
for d in dmi-other dmi-near no-such-file; do
  KAIZIAN_DMI_PRODUCT_NAME=$work/$d bash "$REPO/base/bin/kaizian-hw-macbook8-1" && r=yes || r=no
  is "kaizian-hw-macbook8-1 refuses $d" no "$r"
done
KAIZIAN_PCI_DEVICES_PATH=$work/pci-cam bash "$REPO/base/bin/kaizian-hw-facetimehd" && r=yes || r=no
is "kaizian-hw-facetimehd finds 14e4:1570" yes "$r"
KAIZIAN_PCI_DEVICES_PATH=$work/pci-nocam bash "$REPO/base/bin/kaizian-hw-facetimehd" && r=yes || r=no
is "kaizian-hw-facetimehd: Broadcom Wi-Fi is not the camera" no "$r"


# Both drivers are limited to the kernels they build on, so DKMS skips any other kernel instead of
# failing apt (a backports 7.x kernel's headers failed the archive's install test once).
for f in "$REPO"/debs/recipes/kaizian-{macbook8-1-speakers,facetimehd}-dkms/debian/*.dkms; do
    is "${f##*/} names the kernels it builds on" yes "$(grep -qE '^BUILD_EXCLUSIVE_KERNEL="\^6' "$f" && echo yes || echo no)"
done

(( failures == 0 )) && echo "macbook8-1: all passed" || { echo "macbook8-1: $failures failed" >&2; exit 1; }
