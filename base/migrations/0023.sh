echo "Workspaces: its saved spaces, their names and its bar settings move to Kaizian names"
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
exit 0
