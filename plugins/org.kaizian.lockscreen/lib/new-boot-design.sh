#!/bin/bash
# A new boot screen layout from the template, under the next free my-boot
# name in ~/.config/kaizian/boot-designs: prints the name.
#   new-boot-design.sh <template.conf>
# shellcheck source=extras/safe-paths.sh
source "$(dirname "$0")/../extras/safe-paths.sh" || exit 1
dir="$HOME/.config/kaizian/boot-designs"
safe_dir "$dir"
name=my-boot
i=2
while [[ -e $dir/$name.conf || -L $dir/$name.conf ]]; do
  name="my-boot-$i"
  i=$((i + 1))
done
put_file "$dir" "$name.conf" < "$1" && echo "$name"
