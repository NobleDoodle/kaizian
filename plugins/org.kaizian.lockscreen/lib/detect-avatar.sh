#!/bin/bash
# The account's picture, where one is found: prints its path.
#   detect-avatar.sh
# Run by Service.qml through Bounded.run.
for f in "$HOME/.config/kaizian/lock-avatar.png" "$HOME/.config/kaizian/lock-avatar.jpg" \
         "$HOME/.config/kaizian/lock-avatar.jpeg" "$HOME/.config/kaizian/lock-avatar.webp" \
         "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do
  [[ -f $f ]] && { echo "$f"; exit 0; }
done
