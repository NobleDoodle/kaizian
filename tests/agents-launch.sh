#!/usr/bin/env bash
# kaizian-agent and kaizian-agent-make: the command line each agent is launched with (prompt,
# resume, account home, provider model), and what happens with no default, AI off or a bad flag.
# Every agent, the terminal launcher, notifications and the clipboard are stubs that record their
# arguments; HOME is a scratch folder. Nothing is launched. Exits 1 on a finding.
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0
is() { # <what> <expected> <actual>
  if [[ $2 == "$3" ]]; then echo "ok    $1"
  else echo "FAIL  $1" >&2; printf '      expected: %s\n      got:      %s\n' "$2" "$3" >&2; failures=$((failures + 1)); fi
}
work=$(mktemp -d -t kz-cmd-agents.XXXXXX); trap 'rm -rf "$work"' EXIT

stubs=$work/bin
mkdir -p "$stubs"
# A recording stub: its name and arguments, shell-quoted, one call per line.
record() {
  cat >"$stubs/$1" <<'SH'
#!/bin/bash
{ printf '%s' "${0##*/}"; (($#)) && printf ' %q' "$@"; printf '\n'; } >>"$CALLS"
SH
  chmod +x "$stubs/$1"
}
for agent in opencode agy copilot crush claude grok codex cursor-agent hermes muse omp ori pi kimi qwen dsh mcode \
  freebuff kilo devin amp openclaw kaizian-launch-openclaw kaizian-launch-tui kaizian-shell kaizian-notification-send \
  kaizian-games-vibes-launch kaizian-launch-floating-terminal-with-presentation; do
  record "$agent"
done
cat >"$stubs/opencode" <<'SH'
#!/bin/bash
if [[ $1 == models ]]; then printf '%s\n' "$OPENCODE_MODELS"; exit 0; fi
{ printf '%s' "${0##*/}"; (($#)) && printf ' %q' "$@"; printf '\n'; } >>"$CALLS"
SH
for s in kaizian-install-ai-cli kaizian-pkg-present; do printf "#!/bin/sh\nexit 1\n" >"$stubs/$s"; done
cat >"$stubs/kaizian-default-agent" <<'SH'
#!/bin/bash
[[ -n ${DEFAULT_AGENT:-} ]] && echo "$DEFAULT_AGENT"
exit 0
SH
cat >"$stubs/kaizian-agent-account-home" <<'SH'
#!/bin/bash
printf '%s\n' "${ACCOUNT_HOME:-}"
SH
cat >"$stubs/wl-copy" <<'SH'
#!/bin/bash
{ printf 'wl-copy '; cat; printf '\n'; } >>"$CALLS"
SH
cat >"$stubs/kaizian-i18n" <<'SH'
#!/bin/bash
echo "$*"
SH
chmod +x "$stubs"/*

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config XDG_DATA_HOME=$work/home/.local/share XDG_STATE_HOME=$work/home/.local/state XDG_CACHE_HOME=$work/home/.cache XDG_RUNTIME_DIR=$work/run
export KAIZIAN_PATH=$REPO/base PATH=$stubs:$REPO/base/bin:/usr/bin:/bin CALLS=$work/calls
mkdir -p "$HOME/Work" "$XDG_RUNTIME_DIR"
unset CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOME KAIZIAN_AGENT_CLAUDE_HOME KAIZIAN_AGENT_CODEX_HOME KAIZIAN_AGENT_GROK_HOME

# run <command> [args...]: the calls it made, then "exit <status>" and its stderr.
run() {
  : >"$CALLS"
  local status err
  err=$(cd "$HOME" && "$@" 2>&1 >/dev/null)
  status=$?
  cat "$CALLS"
  printf 'exit %s' "$status"
  [[ -n $err ]] && printf ' %s' "$err"
}
agent() { DEFAULT_AGENT=${DEFAULT_AGENT-claude} run kaizian-agent "$@"; }
tui='kaizian-launch-tui --app-id=org.kaizian.agent'
none='env -u CLAUDE_CONFIG_DIR KAIZIAN_AGENT_CLAUDE_HOME='

# ---- Each agent with no prompt, then with a prompt that starts with a dash.
p='-n fix it'
declare -A plain=(
  [opencode]='opencode --auto' [agy]='--title=◆\ Antigravity agy --dangerously-skip-permissions'
  [copilot]='copilot --allow-all' [crush]='crush --yolo'
  [claude]="$none claude --permission-mode auto"
  [grok]='env -u GROK_HOME KAIZIAN_AGENT_GROK_HOME= grok --permission-mode bypassPermissions'
  [openclaw]='kaizian-launch-openclaw --tui'
  [codex]='env -u CODEX_HOME KAIZIAN_AGENT_CODEX_HOME= codex --approve-for-me'
  [cursor-agent]='cursor-agent --yolo --trust' [hermes]='hermes --yolo' [muse]='muse --approval-mode never'
  [omp]='omp --auto-approve' [ori]='ori code' [pi]='pi' [kimi]='kimi --yolo' [qwen]='qwen --yolo'
  [dsh]='env DSH_PERMISSION_MODE=danger-full-access dsh web' [mcode]='mcode' [freebuff]='freebuff'
  [kilo]='kilo --auto' [devin]='devin --permission-mode dangerous --respect-workspace-trust false'
  [amp]='amp --dangerously-allow-all'
)
declare -A prompted=(
  [opencode]='opencode --auto --prompt -n\ fix\ it'
  [agy]='--title=◆\ Antigravity agy --dangerously-skip-permissions --prompt-interactive -n\ fix\ it'
  [copilot]='copilot --allow-all --interactive -n\ fix\ it' [crush]='crush run -n\ fix\ it'
  [claude]="$none claude --permission-mode auto -- -n\ fix\ it"
  [grok]='env -u GROK_HOME KAIZIAN_AGENT_GROK_HOME= grok --permission-mode bypassPermissions -- -n\ fix\ it'
  [openclaw]='kaizian-launch-openclaw --tui --message -n\ fix\ it'
  [codex]='env -u CODEX_HOME KAIZIAN_AGENT_CODEX_HOME= codex --approve-for-me -- -n\ fix\ it'
  [cursor-agent]='cursor-agent --yolo --trust agent -- -n\ fix\ it'
  [hermes]='env -u HERMES_SESSION_SOURCE hermes chat --yolo --tui --query=-n\ fix\ it'
  [muse]='muse --approval-mode never -- -n\ fix\ it' [omp]='omp --auto-approve -- -n\ fix\ it'
  [ori]='ori code --interactive --prompt -n\ fix\ it' [pi]='pi -n\ fix\ it' [kimi]='kimi --prompt -n\ fix\ it'
  [qwen]='qwen --yolo --prompt-interactive=-n\ fix\ it'
  [dsh]='env DSH_PERMISSION_MODE=danger-full-access dsh web' [mcode]='mcode -- -n\ fix\ it' [freebuff]='freebuff'
  [kilo]='kilo --auto --prompt=-n\ fix\ it'
  [devin]='devin --permission-mode dangerous --respect-workspace-trust false -- -n\ fix\ it'
  [amp]="bash -c $(printf %q 'printf "%s\n" "$1" | exec "$0" --dangerously-allow-all') amp -n\\ fix\\ it"
)
for id in "${!plain[@]}"; do
  is "$id: no prompt" "$tui ${plain[$id]}"$'\nexit 0' "$(agent --agent "$id")"
  expected="$tui ${prompted[$id]}"
  case $id in
  dsh) expected=$'wl-copy -n fix it\nkaizian-notification-send -g 󰅇 agents.promptOnClipboard\\ DeepSeek\\ Harness agents.promptOnClipboardBody\n'$expected ;;
  freebuff) expected=$'wl-copy -n fix it\nkaizian-notification-send -g 󰅇 agents.promptOnClipboard\\ Freebuff agents.promptOnClipboardBody\n'$expected ;;
  esac
  is "$id: a prompt" "$expected"$'\nexit 0' "$(agent --agent "$id" --prompt "$p")"
done
is "the default agent when none is named" "$tui $none claude --permission-mode auto"$'\nexit 0' "$(agent)"
is "--inline runs the agent itself" "pi"$'\nexit 0' "$(agent --agent pi --inline)"
is "--app-id names the window's class" "kaizian-launch-tui --app-id=org.kaizian.pi pi"$'\nexit 0' "$(agent --agent pi --app-id=org.kaizian.pi)"

# ---- Resume.
is "claude --session" "$tui $none claude --permission-mode auto --resume s1"$'\nexit 0' "$(agent --agent claude --session s1)"
is "claude --continue" "$tui $none claude --permission-mode auto --continue"$'\nexit 0' "$(agent --agent claude --continue)"
is "codex --session" "$tui env -u CODEX_HOME KAIZIAN_AGENT_CODEX_HOME= codex --approve-for-me resume s1"$'\nexit 0' "$(agent --agent codex --session s1)"
is "codex --continue" "$tui env -u CODEX_HOME KAIZIAN_AGENT_CODEX_HOME= codex --approve-for-me resume --last"$'\nexit 0' "$(agent --agent codex --continue)"
is "opencode --session" "$tui opencode --auto --session s1"$'\nexit 0' "$(agent --agent opencode --session s1)"
is "agy --session" "$tui --title=◆\\ Antigravity agy --dangerously-skip-permissions --conversation s1"$'\nexit 0' "$(agent --agent agy --session s1)"
is "pi --continue" "$tui pi --continue"$'\nexit 0' "$(agent --agent pi --continue)"
is "kilo --session" "$tui kilo --auto --session s1"$'\nexit 0' "$(agent --agent kilo --session s1)"
is "an agent that can't resume" "exit 2 copilot does not support --session or --continue; omit it to open a new session with --prompt." "$(agent --agent copilot --session s1)"
is "--session with --continue" "exit 2 Use either --session or --continue, not both." "$(agent --agent claude --session s1 --continue)"

# ---- Account homes: the selected account, an explicit one, and the primary's empty home.
is "claude's selected account home" "$tui env -u CLAUDE_CONFIG_DIR KAIZIAN_AGENT_CLAUDE_HOME=/acc/two CLAUDE_CONFIG_DIR=/acc/two claude --permission-mode auto"$'\nexit 0' \
  "$(ACCOUNT_HOME=/acc/two agent --agent claude)"
is "--account-home= overrides it" "$tui env -u CODEX_HOME KAIZIAN_AGENT_CODEX_HOME=/acc/x CODEX_HOME=/acc/x codex --approve-for-me"$'\nexit 0' \
  "$(ACCOUNT_HOME=/acc/two agent --agent codex --account-home=/acc/x)"
is "an inherited home is kept" "$tui env CLAUDE_CONFIG_DIR=/own claude --permission-mode auto"$'\nexit 0' \
  "$(CLAUDE_CONFIG_DIR=/own agent --agent claude)"
is "a parent's pin is not inherited" "$tui env -u CLAUDE_CONFIG_DIR KAIZIAN_AGENT_CLAUDE_HOME=/acc/two CLAUDE_CONFIG_DIR=/acc/two claude --permission-mode auto"$'\nexit 0' \
  "$(CLAUDE_CONFIG_DIR=/acc/one KAIZIAN_AGENT_CLAUDE_HOME=/acc/one ACCOUNT_HOME=/acc/two agent --agent claude)"

# ---- --provider: OpenCode on the provider's model, the one last used there first.
mkdir -p "$XDG_STATE_HOME/opencode" "$XDG_STATE_HOME/kaizian/agents/usage"
export OPENCODE_MODELS=$'fireworks-ai/accounts/fireworks/models/kimi-k3\nfireworks-ai/accounts/fireworks/models/deepseek-v4p1-flash\nopenrouter/x/y'
echo '{"modelUsage": {"deepseek-v4.1-flash": {"input": 900}, "kimi-k3": {"input": 5}}}' >"$XDG_STATE_HOME/kaizian/agents/usage/fireworks.json"
is "--provider picks the most used model" \
  "$tui env OPENCODE_CONFIG_CONTENT=\\{\\\"model\\\":\\\"fireworks-ai/accounts/fireworks/models/deepseek-v4p1-flash\\\"\\} opencode --auto --standalone"$'\nexit 0' \
  "$(agent --provider fireworks)"
echo '{"recent": [{"providerID": "fireworks-ai", "modelID": "accounts/fireworks/models/kimi-k3"}]}' >"$XDG_STATE_HOME/opencode/model.json"
is "--provider prefers the model last used there" \
  "$tui env OPENCODE_CONFIG_CONTENT=\\{\\\"model\\\":\\\"fireworks-ai/accounts/fireworks/models/kimi-k3\\\"\\} opencode --auto --standalone"$'\nexit 0' \
  "$(agent --provider fireworks)"
is "--provider with no models listed opens as it was" "$tui opencode --auto"$'\nexit 0' "$(agent --provider zai)"

# ---- No default, AI off, a stray argument.
is "no default agent" "exit 1 Choose default agent with: kaizian default agent <name>" "$(DEFAULT_AGENT='' agent)"
is "--pick opens the agents panel" "kaizian-shell kaizian.agents open"$'\nexit 0' "$(DEFAULT_AGENT='' agent --pick)"
is "--pick keeps a prompt on the clipboard" \
  $'wl-copy make a game\nkaizian-notification-send -g 󰅇 agents.chooseForPrompt agents.promptOnClipboardBody\nkaizian-shell kaizian.agents open\nexit 0' \
  "$(DEFAULT_AGENT='' agent --pick --prompt 'make a game')"
is "--local-model is gone" $'exit 1 Unexpected argument: --local-model\nTo pass a prompt: kaizian agent prompt "--local-model q"' "$(agent --local-model q)"
is "--check is gone" $'exit 1 Unexpected argument: --check\nTo pass a prompt: kaizian agent prompt "--check"' "$(agent --check)"
is "an unknown default" "exit 1 nope is not installed. Choose an installed agent with: kaizian default agent <name>" "$(DEFAULT_AGENT=nope agent)"
is "a bare prompt is refused" $'exit 1 Unexpected argument: fix\nTo pass a prompt: kaizian agent prompt "fix it"' "$(agent fix it)"
mkdir -p "$XDG_STATE_HOME/kaizian/toggles"; touch "$XDG_STATE_HOME/kaizian/toggles/ai-off"
is "AI off" "exit 1 AI is off. Turn it on with: kaizian ai on" "$(agent --agent pi)"
rm "$XDG_STATE_HOME/kaizian/toggles/ai-off"

# ---- kaizian-agent-make: the task goes to kaizian-agent, a game to Game Vibes Studio.
make() { run kaizian-agent-make "$@"; }
theme_prompt="Make me a new Kaizian theme. Ask me what look or inspiration I have in mind, then build it following the kaizian-make-theme skill and switch to it."
game_prompt="Make me a new game for my Kaizian desktop. Ask me what kind of game I'd like, or which game in Game Vibes to keep working on, then build it following the kaizian-make-game skill and open it in Game Vibes."
q() { printf '%q' "$1"; }
is "make theme" "$tui $none claude --permission-mode auto -- $(q "$theme_prompt")"$'\nexit 0' "$(DEFAULT_AGENT=claude make theme)"
is "make --agent pi theme" "$tui pi $(q "$theme_prompt")"$'\nexit 0' "$(make --agent pi theme)"
is "make game opens Studio" "kaizian-games-vibes-launch --new"$'\nexit 0' "$(make game)"
is "make --agent claude game" "kaizian-games-vibes-launch --new --agent claude"$'\nexit 0' "$(make --agent claude game)"
is "make --agent kimi game asks the agent" "$tui kimi --prompt $(q "$game_prompt")"$'\nexit 0' "$(make --agent kimi game)"
is "make with no target" "exit 1 Usage: kaizian-agent-make [--agent <id> | --provider <id>] <theme|plugin|app|game>" "$(make)"
is "make --local-model is gone" "exit 1 Usage: kaizian-agent-make [--agent <id> | --provider <id>] <theme|plugin|app|game>" "$(make --local-model q game)"

# ---- The Hermes installer's modes: --check answers without installing anything.
is "hermes cli: --check with no Hermes" "exit 1" "$(run kaizian-install-hermes-cli --check)"
is "hermes cli: no mode is not --now" "exit 1 Usage: kaizian-install-hermes-cli <--check|--now>" "$(run kaizian-install-hermes-cli)"
is "hermes cli: --retire-mise is gone" "exit 1 Usage: kaizian-install-hermes-cli <--check|--now>" "$(run kaizian-install-hermes-cli --retire-mise)"
is "hermes cli: --check left no trace" "" "$(ls -A "$HOME/.hermes" "$HOME/.local/bin" 2>/dev/null)"

# ---- The OpenClaw installer's modes, likewise.
is "openclaw cli: --check with no OpenClaw" "exit 1" "$(run kaizian-install-openclaw-cli --check)"
is "openclaw cli: no mode is not --now" "exit 1 Usage: kaizian-install-openclaw-cli <--check|--now>" "$(run kaizian-install-openclaw-cli)"
is "openclaw cli: --check left no trace" "" "$(ls -A "$HOME/.openclaw" "$HOME/.local/bin" "$XDG_STATE_HOME/kaizian/openclaw-stopped" 2>/dev/null)"

# ---- Migration 0026: a default of "local" is cleared; any other default stays.
defaults=$HOME/.config/kaizian/defaults
mkdir -p "$defaults"
migrate() { (cd "$HOME" && bash "$REPO/base/migrations/0026.sh" >/dev/null) && cat "$defaults/agent" 2>/dev/null; ls "$defaults"; }
echo local >"$defaults/agent"; echo qwen3-gufo >"$defaults/local-model"
is "0026 clears a local default and its model" "" "$(migrate)"
echo codex >"$defaults/agent"
is "0026 keeps another default" $'codex\nagent' "$(migrate)"
rm -rf "$defaults"
is "0026 with no defaults" "exit 0" "$(run bash "$REPO/base/migrations/0026.sh" | tail -1)"

((failures == 0)) && echo "all passed" || { echo "$failures failed" >&2; exit 1; }
