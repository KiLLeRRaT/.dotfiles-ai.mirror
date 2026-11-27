#!/usr/bin/env bash
# Claude Code Stop/Notification hook: dunst notification whose middle-click
# (default action) focuses the i3 window, tmux window and pane running Claude.
set -euo pipefail

# Print the X window ids of the Alacritty process that owns a tmux client.
alacritty_windows() {
	local pid=$1 comm
	for _ in {1..10}; do
		comm=$(ps -o comm= -p "$pid" 2>/dev/null) || return 1
		if [[ $comm == alacritty ]]; then
			xdotool search --pid "$pid" 2>/dev/null
			return
		fi
		pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
		[[ -n $pid && $pid != 0 ]] || return 1
	done
	return 1
}

session_client_pid() {
	tmux list-clients -t "$1" -F '#{client_pid} #{client_name}' 2>/dev/null |
		head -n1 | cut -d' ' -f1
}

is_watched() {
	local pane=$1 session=$2 cpid active
	[[ $(tmux display -p -t "$pane" '#{pane_active}#{window_active}') == 11 ]] || return 1
	cpid=$(session_client_pid "$session")
	[[ -n $cpid ]] || return 1
	active=$(xdotool getactivewindow 2>/dev/null) || return 1
	alacritty_windows "$cpid" | grep -qx "$active"
}

focus() {
	local pane=$1 session cpid latest client_name wid
	session=$(tmux display -p -t "$pane" '#{session_name}' 2>/dev/null) || return 0
	cpid=$(session_client_pid "$session")
	if [[ -z $cpid ]]; then
		# Nothing attached to that session: hijack the most recently used client.
		latest=$(tmux list-clients -F '#{client_activity} #{client_pid} #{client_name}' |
			sort -n | tail -n1)
		[[ -n $latest ]] || return 0
		read -r _ cpid client_name <<<"$latest"
		tmux switch-client -c "$client_name" -t "$pane"
	fi
	while read -r wid; do
		# i3-msg exits 0 even when no window matches, so check the reply.
		if i3-msg "[id=$wid] focus" 2>/dev/null | jq -e '.[0].success' >/dev/null 2>&1; then
			break
		fi
	done < <(alacritty_windows "$cpid" || true)
	tmux select-window -t "$pane"
	tmux select-pane -t "$pane"
}

if [[ ${1:-} == --worker ]]; then
	pane=$2 urgency=$3 title=$4 body=$5
	action=$(notify-send -a claude -u "$urgency" -t 0 -A default=Focus --wait \
		-h "string:x-dunst-stack-tag:claude-$pane" "$title" "$body" || true)
	[[ $action == default ]] && focus "$pane"
	exit 0
fi

# Hook mode: a hook failure must never break Claude.
trap 'exit 0' ERR

input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
message=$(jq -r '.message // empty' <<<"$input")

title="Claude: ${cwd##*/}"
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
is_watched "$TMUX_PANE" "${location%:*}" && exit 0

setsid -f "$0" --worker "$TMUX_PANE" "$urgency" "$title" "$status — $location" \
	</dev/null >/dev/null 2>&1
exit 0
