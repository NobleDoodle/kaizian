#!/bin/bash
# The Settings walk over its pages a few at a time, a fresh Settings for each batch: in one long
# run (some 40 minutes) the keys stopped reaching Settings and the last pages failed row after
# row. settings-walk.py skips what results.tsv already has, so each batch adds to one record.
# Then the account's settings are put back as they were before the walk (account.sh): the
# walk's own "put back" writes values the account never had, and misses some.
#   settings-batches.sh [page...]   (WALK_BATCH pages at a time, 5 by default; started by
#                                    sway-walk.sh and settings-walk.sh, with WALK_OUT set)
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=account.sh
source "$here/account.sh"
batch=${WALK_BATCH:-5}
pages=("$@")
if ((${#pages[@]} == 0)); then
    mapfile -t pages < <(python3 "$here/inventory.py" --tsv | awk -F'\t' '$2 == "settings-page" { print $3 }')
fi
for ((i = 0; i < ${#pages[@]}; i += batch)); do
    echo "== pages: ${pages[*]:i:batch}"
    python3 "$here/settings-walk.py" "${pages[@]:i:batch}"
    qs -p "$KAIZIAN_SETTINGS_DIR" ipc call settings close >/dev/null 2>&1
    sleep 2
done
account_restore "$WALK_OUT/snapshot" "$WALK_OUT/restore.log"
echo "account restored ($WALK_OUT/restore.log)"
