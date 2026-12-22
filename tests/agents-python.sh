#!/usr/bin/env bash
# The agents commands' Python tests (tests/agents/*_test.py): the account registry, account copy
# and the usage collectors, each in a scratch HOME with no network. Exits 1 on a failure.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$REPO/tests/agents" || exit 1
# No collector or account command may reach the network: a namespace without one where the
# kernel allows it, else a proxy that refuses every connection.
if unshare -rn true 2>/dev/null; then
  exec unshare -rn python3 -B -m unittest discover -p '*_test.py' "$@"
fi
export http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9
exec python3 -B -m unittest discover -p '*_test.py' "$@"
