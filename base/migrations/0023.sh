echo "Workspaces: its state moves to Kaizian names, and the swipe up is its own with AI off"
# Workspaces (kaizian.msn-ctrl) keeps its state in ~/.local/state/kaizian/workspaces-*.json.
# An account's files under the plugin's earlier names move there. Where a new file is already
# there, the plugin wrote it after the update and it wins. A symlink is left for its owner.
# Takes effect at the next shell start.
state=$HOME/.local/state/kaizian
[[ -d $state ]] || exit 0
for kind in spaces space-names settings; do
  old=$state/omission-$kind.json
  new=$state/workspaces-$kind.json
  [[ -f $old && ! -L $old ]] || continue
  if [[ -e $new || -L $new ]]; then
    rm -f -- "$old"
  else
    mv -- "$old" "$new"
  fi
done

# Workspaces' keys and swipes are now default bindings, so the copy of the AI-off bindings an
# account holds while AI is off no longer unsets the three-finger swipe up: it only keeps the
# swipe from opening the AI console. A copy Kaizian shipped is replaced with the new one; one
# the account changed is left as it is. Takes effect at the next Hyprland config reload.
copy=$state/toggles/hypr/ai-off.lua
shipped_ai_off=/usr/share/kaizian/ai-off.lua
if [[ -f $copy && ! -L $copy && -f $shipped_ai_off ]]; then
  sum=$(sha256sum < "$copy")
  case ${sum%% *} in
    a34fcb95d83a9bfe605880a191071984f40ac6cefdc4b0691430e7c30bb30598) install -m 0644 "$shipped_ai_off" "$copy" ;;
  esac
fi
exit 0
