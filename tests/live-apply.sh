#!/usr/bin/env bash
# From the development machine: copies this repo to an installed Kaizian test machine and
# runs tests/live-target.sh there as root (see that file for the stages).
#   tests/live-apply.sh packages|desktop|user|boot|all
#   KAIZIAN_LIVE=claude@host KAIZIAN_LIVE_KEY=~/.ssh/key tests/live-apply.sh ...
# The account needs passwordless sudo (a temporary test account, never a person's own).
set -euo pipefail
HOST=${KAIZIAN_LIVE:?set KAIZIAN_LIVE=user@host}
KEY=${KAIZIAN_LIVE_KEY:-$HOME/.ssh/kaizian-test}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SSH="ssh -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes"
rsync -a --delete --exclude .git --exclude out --exclude extras-bin --exclude extras-debs -e "$SSH" "$REPO/" "$HOST:kaizian/"
# KZ_SSH_FROM: the address the test machine sees this SSH connection come from (after any
# router or Tailscale hop); its firewall lets SSH in from there. Stage names only, so the
# arguments need no quoting.
# shellcheck disable=SC2086,SC2029
$SSH "$HOST" "sudo KZ_SSH_FROM=\${SSH_CLIENT%% *} bash kaizian/tests/live-target.sh $*"
