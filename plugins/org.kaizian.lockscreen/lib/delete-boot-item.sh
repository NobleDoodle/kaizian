#!/bin/bash
# Deletes a boot screen item of the user's: a video, or a custom layout with its
# lock design, and their previews.
#   delete-boot-item.sh <video:name | custom:name> <lock-videos dir> <boot-designs dir> <designs dir> <previews dir>
# Run by Service.qml through Bounded.run.
set -e
id="$1"; videos="$2"; bootdir="$3"; lockdir="$4"; previews="$5"
# The caller checks the name too; a separator or a dot-dot never gets here.
case "${id#*:}" in */* | .* | *..* | "") exit 1 ;; esac
case "$id" in
  video:*)
    f="${id#video:}"
    rm -f -- "$videos/$f"
    rm -f -- "$previews/video-$f-"*.png
    ;;
  custom:*)
    n="${id#custom:}"
    rm -f -- "$bootdir/$n.conf"
    rm -f -- "$lockdir/$n.qml"
    rm -f -- "$previews/custom-$n-"*.png
    ;;
esac
