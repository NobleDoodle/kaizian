# Part of Kaizian Settings. Sourced by bin/settings-helper; not run on its own.
#
# What the coding agent on this machine has been spending.
#
# None of it is computed here. `kaizian-agent-usage-<provider>` already
# collects the whole picture — local transcript stats, the provider's own
# authoritative rate limits, the fallbacks for machines with no transcripts —
# and prints it as one display-ready record. Kaizian's agents panel reads
# exactly that record and nothing else; so does this page. Recomputing any of
# it here would be a second answer to a question that already has one.

# Every collector on this machine: kaizian-agent-usage-<provider>, the agents panel's source,
# one per agent or provider (kaizian-agent-usage-update refreshes them and is not one).
usage_providers() {
  compgen -c kaizian-agent-usage- 2>/dev/null | sed -n 's/^kaizian-agent-usage-//p' \
    | grep -vx update | grep -E '^[a-z0-9][a-z0-9-]*$' | sort -u
}

# The default agent's own collector (Cursor's agent is cursor-agent, its collector cursor), or
# the first one there is, so a machine whose agent has none still gets the page.
usage_provider() {
  local current providers name
  current=$(agents_state | jq -r '.current // ""' 2>/dev/null)
  providers=$(usage_providers)
  for name in "$current" "${current%-agent}"; do
    [[ -n $name ]] && grep -qx -- "$name" <<<"$providers" && { printf '%s' "$name"; return; }
  done
  head -n1 <<<"$providers"
}

# The record, as the provider's own collector prints it. Not forced: `--force`
# re-authenticates and re-reads every transcript, which is a page-open cost
# nobody asked for. The refresh subcommand exists for when they do.
usage_record() {
  local provider=${1:-}
  [[ -n $provider ]] || { echo '{}'; return; }
  command -v "kaizian-agent-usage-$provider" >/dev/null 2>&1 || { echo '{}'; return; }
  # A longer bound than the other readers: this one can be reading a year of
  # transcripts on a first run.
  emit_json "$(timeout 30 "kaizian-agent-usage-$provider" 2>/dev/null \
    | head -c "$KAIZIAN_SETTINGS_READ_MAX")" '{}'
}

usage_state() {
  local provider record available
  provider=$(usage_provider)
  record=$(usage_record "$provider")

  # Which providers this machine could show at all, for the picker.
  available=$(usage_providers | jq -Rc -s '[ split("\n")[] | select(length > 0) ]')

  jq -cn --arg provider "$provider" \
    --argjson record "${record:-{\}}" \
    --argjson available "${available:-[]}" '''
    # Tokens rather than messages for the model table and the daily bars: a
    # message is not a unit of anything comparable — one can be a word or a
    # repository — and the limits the provider enforces are counted in tokens.
    ( [ $record.modelUsage // {} | to_entries[]
        | { model: .key,
            tokens: ((.value.inputTokens // 0) + (.value.outputTokens // 0)
                     + (.value.cacheCreationInputTokens // 0)
                     + (.value.cacheReadInputTokens // 0)) } ]
      | sort_by(-.tokens) ) as $models
    | ( $models | map(.tokens) | add // 0 ) as $total
    | { provider: $provider,
        available: $available,
        name: ($record.name // ""),
        tier: ($record.tierLabel // ""),
        updatedAt: ($record.updatedAt // ""),
        statusText: ($record.usageStatusText // ""),
        ready: ($record.ready // false),
        prompts: ($record.totalPrompts // null),
        sessions: ($record.totalSessions // null),
        tokens: $total,
        limits: [ $record.limits[]? | { label: (.title // .label // ""),
                                        percent: ((.percent // 0) * 100 | round),
                                        resetsAt: (.resetsAt // "") } ],
        days: [ $record.recentDays[]? | { date: (.date // ""),
                                          tokens: (.messageCount // 0) } ],
        models: [ $models[] | . + { share: (if $total > 0
                                            then (.tokens / $total * 100 | round)
                                            else 0 end) } ] }'''
}

usage_cmd() {
  case ${1:-state} in
    state|poll) usage_state ;;
    # What --force is for: re-read everything and re-ask the provider.
    refresh) shift
      local provider=${1:-}
      [[ -n $provider ]] || provider=$(usage_provider)
      [[ -n $provider ]] || die "no agent usage provider on this machine"
      usage_providers | grep -qx -- "$provider" || die "no usage collector for $provider"
      timeout 60 "kaizian-agent-usage-$provider" --force >/dev/null 2>&1 ;;
    *) die "usage: settings-helper usage poll|refresh [provider]" ;;
  esac
}
