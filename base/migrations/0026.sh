echo "Agents: a default agent of \"local\" is cleared, since Kaizian has no local models"
# A default of "local" opened Pi on a local model, which Kaizian doesn't ship, so every launch
# failed. With the default cleared, the agent key and menu offer the agents panel to choose one,
# as on a new account. The model that default pinned goes with it.
defaults=$HOME/.config/kaizian/defaults
rm -f -- "$defaults/local-model"
[[ -f $defaults/agent ]] || exit 0
read -r agent < "$defaults/agent"
[[ $agent == local ]] && rm -f -- "$defaults/agent"
exit 0
