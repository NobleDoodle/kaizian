#!/usr/bin/env bash
# From the development machine: copies this repo to an installed Kaizian test machine and
# runs tests/live-target.sh there as root (see that file for the stages).
#   tests/live-apply.sh packages|desktop|user|boot|all
#   KAIZIAN_LIVE=claude@host KAIZIAN_LIVE_KEY=~/.ssh/key tests/live-apply.sh ...
# The account needs passwordless sudo (a temporary test account, never a person's own).
set -euo pipefail
HOST=${KAIZIAN_LIVE:-claude@192.168.86.245}
KEY=${KAIZIAN_LIVE_KEY:-$HOME/.ssh/kaizian-test}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SSH="ssh -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes"
rsync -a --delete --exclude .git --exclude out --exclude extras-bin -e "$SSH" "$REPO/" "$HOST:kaizian/"
# shellcheck disable=SC2086
$SSH "$HOST" sudo bash kaizian/tests/live-target.sh "$@"
