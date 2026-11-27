#!/usr/bin/env bash
# Claude Code Stop/Notification hook: dunst notification whose middle-click
# (default action) focuses the i3 window, tmux window and pane running Claude.
set -euo pipefail

# alacritty_windows, current_pane, is_watched and focus live in claude-nav.sh.
# shellcheck source=claude-nav.sh
source "${BASH_SOURCE[0]%/*}/claude-nav.sh"

if [[ ${1:-} == --worker ]]; then
	pane=$2 urgency=$3 title=$4 body=$5 id='' action=''
	# notify-send -p prints the id first, then (with --wait) the action name, if any.
	# A closed notification (gdbus CloseNotification) prints no action, so nothing is focused.
	while read -r line; do
		if [[ -z $id ]]; then
			id=$line
			tmux set -p -t "$pane" @claude_notify_id "$id" || true
		else
			action=$line
		fi
	done < <(stdbuf -oL notify-send -p -a claude -u "$urgency" -t 0 -A default=Focus --wait \
		-h "string:x-dunst-stack-tag:claude-$pane" "$title" "$body" || true)
	[[ $action == default ]] && focus "$pane"
	[[ $(tmux show -pv -t "$pane" @claude_notify_id 2>/dev/null) == "$id" ]] &&
		tmux set -pu -t "$pane" @claude_notify_id
	exit 0
fi

# Hook mode: a hook failure must never break Claude.
trap 'exit 0' ERR

input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
message=$(jq -r '.message // empty' <<<"$input")

title="🔔 Claude: ${cwd##*/}"
if [[ $event == Notification ]]; then
	urgency=critical
	status=${message:-Needs attention}
else
	urgency=normal
	status=Finished
fi

if [[ -z ${TMUX_PANE:-} ]]; then
	notify-send -a claude -u "$urgency" "$title" "$status" || true
	exit 0
fi

location=$(tmux display -p -t "$TMUX_PANE" '#{session_name}:#{window_index}')
is_watched "$TMUX_PANE" && exit 0

setsid -f "$0" --worker "$TMUX_PANE" "$urgency" "$title" "$status — $location" \
	</dev/null >/dev/null 2>&1
exit 0
