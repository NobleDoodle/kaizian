# shellcheck shell=bash
# Sourced by debs/build.sh (in its container) and debs/pack-extras.sh: rewrites ABI.env and
# SHA256SUMS in the current folder so they describe every .deb in it, which is what
# debs/promote.sh checks. Needs dpkg-deb.

# ABI.env and SHA256SUMS always describe the .debs that are there, whatever was built when.
manifest() {
    local d p list=""
    sha256sum -- *.deb > SHA256SUMS
    for d in *.deb; do list+="${list:+ }$(dpkg-deb -f "$d" Package)=$(dpkg-deb -f "$d" Version)"; done
    {
        echo "# Written by debs/build.sh or debs/pack-extras.sh."
        echo "PACKAGES=\"$list\""
        for d in kaizian-hyprbars_*.deb; do
            [[ -f $d ]] || continue
            p=$(dpkg-deb -f "$d" Depends)
            echo "HYPRLAND_BP_VERSION=$(sed -n 's/.*\bhyprland (= \([^)]*\)).*/\1/p' <<<"$p")"
            echo "HYPRLAND_ABI=$(grep -o 'hyprland-abi-[0-9a-f]*' <<<"$p")"
            echo "HYPRLAND_ABI_HASH=$(dpkg-deb -f "$d" Kaizian-Hyprland-ABI)"
        done
    } > ABI.env
}
