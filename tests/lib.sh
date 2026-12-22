# shellcheck shell=bash
# Sourced by the tests, to keep them off the account that runs them.

# test_home <scratch>: HOME and all five XDG folders inside <scratch>. A session exports the
# XDG_*_HOME, so a test that sets HOME alone would still write to the account's own. A test
# that gives one command a HOME of its own gives it that HOME's XDG folders as well.
test_home() {
    mkdir -p "$1/home" "$1/run" && chmod 700 "$1/run"
    export HOME=$1/home XDG_RUNTIME_DIR=$1/run XDG_CONFIG_HOME=$1/home/.config \
        XDG_DATA_HOME=$1/home/.local/share XDG_STATE_HOME=$1/home/.local/state XDG_CACHE_HOME=$1/home/.cache
}
