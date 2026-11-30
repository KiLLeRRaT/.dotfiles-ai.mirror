#!/usr/bin/env bash
# Claude session navigator. Claude panes are tracked with tmux pane options
# (@claude, @claude_state, @claude_waiting_since, @claude_seen, @claude_notify_id).
# Also sourced by claude-notify.sh for the shared window/focus helpers.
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

# The pane the user is looking at: focused window -> its tmux client -> active pane.
current_pane() {
	local active cpid client
	active=$(xdotool getactivewindow 2>/dev/null) || return 1
	while read -r cpid client; do
		if alacritty_windows "$cpid" | grep -qx "$active"; then
			tmux display -p -c "$client" '#{pane_id}'
			return
		fi
	done < <(tmux list-clients -F '#{client_pid} #{client_name}')
	return 1
}

is_watched() {
	[[ $(current_pane || true) == "$1" ]]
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

# One line per Claude pane: id|state|waiting_since|seen|session|window|pane|path
panes() {
	tmux list-panes -a -f '#{==:#{@claude},1}' -F \
		'#{pane_id}|#{@claude_state}|#{@claude_waiting_since}|#{@claude_seen}|#{session_name}|#{window_index}|#{pane_index}|#{pane_current_path}|#{window_name}|#{pane_title}'
}

ids_waiting() {
	panes | awk -F'|' '$2 == "waiting"' | sort -t'|' -k3,3n | cut -d'|' -f1
}

ids_all() {
	panes | LC_ALL=C sort -t'|' -k5,5 -k6,6n -k7,7n | cut -d'|' -f1
}

# cycle <1|-1>: pane ids on stdin; go to the one after/before the current pane (wrapping).
cycle() {
	local step=$1 cur ids i idx=-1
	cur=$(current_pane || true)
	mapfile -t ids
	((${#ids[@]})) || return 0
	for i in "${!ids[@]}"; do
		if [[ ${ids[i]} == "$cur" ]]; then idx=$i; fi
	done
	if ((idx < 0)); then
		if ((step > 0)); then idx=0; else idx=$((${#ids[@]} - 1)); fi
	else
		idx=$(((idx + step + ${#ids[@]}) % ${#ids[@]}))
	fi
	focus "${ids[idx]}"
}

back() {
	local cur ids
	cur=$(current_pane || true)
	mapfile -t ids < <(panes | awk -F'|' -v c="$cur" '$1 != c && $4 != ""' |
		sort -t'|' -k4,4nr | cut -d'|' -f1)
	if [[ -n ${ids[0]:-} ]]; then focus "${ids[0]}"; fi
}

count() {
	local n
	n=$(panes | awk -F'|' '$2 == "waiting" { n++ } END { print n + 0 }')
	if ((n > 0)); then
		printf '#[range=user|claude]🔔 %d#[norange] ' "$n"
	fi
}

pick() {
	local now data sel header
	now=$(date +%s)
	header=$(printf '%-7s  %-24s  %-28s  %s' WAIT CLAUDE 'TMUX SESSION:WINDOW' DIRECTORY)
	data=$(panes)
	sel=$(
		{
			awk -F'|' '$2 == "waiting"' <<<"$data" | sort -t'|' -k3,3nr
			awk -F'|' '$2 != "waiting"' <<<"$data" | LC_ALL=C sort -t'|' -k5,5 -k6,6n -k7,7n
		} | awk -F'|' -v now="$now" '
			function fit(s, w) {
				if (length(s) > w) return substr(s, 1, w - 1) "…"
				return sprintf("%-" w "s", s)
			}
			{
				sub(/.*\//, "", $8)
				t = $10
				for (i = 11; i <= NF; i++) t = t "|" $i
				# drop the status glyph (a single non-ASCII first token) Claude puts in the title
				if (match(t, /^[^ ]+ /)) {
					tok = substr(t, 1, RLENGTH - 1)
					if (length(tok) == 1 && tok !~ /^[ -~]$/) t = substr(t, RLENGTH + 1)
				}
				if ($2 == "waiting") {
					s = now - $3
					age = s < 60 ? s "s" : s < 3600 ? int(s / 60) "m" : int(s / 3600) "h"
					lead = sprintf("🔔 %-4s", age)
				} else {
					lead = "       "
				}
				printf "%s\t%s  %s  %s  %s\n", $1, lead, fit(t, 24), fit($5 ":" $6 " " $9, 28), $8
			}' |
			fzf --reverse --header "$header" --delimiter '\t' --with-nth 2.. \
				--preview 'tmux capture-pane -ep -t {1} -S -30' --preview-window 'right,60%,follow'
	) || return 0
	[[ -n $sel ]] && focus "${sel%%$'\t'*}"
	return 0
}

close_notification() {
	local id
	id=$(tmux show -pv -t "$1" @claude_notify_id 2>/dev/null) || return 0
	[[ -n $id ]] || return 0
	gdbus call --session --dest org.freedesktop.Notifications \
		--object-path /org/freedesktop/Notifications \
		--method org.freedesktop.Notifications.CloseNotification "$id" >/dev/null 2>&1 || true
	tmux set -pu -t "$1" @claude_notify_id
}

# Hook mode: track state on $TMUX_PANE, then (on Stop/Notification) notify.
hook() {
	local pane=${TMUX_PANE:-} input event registered state now opt
	input=$(cat)
	event=$(jq -r '.hook_event_name // empty' <<<"$input")
	if [[ -z $pane ]]; then
		if [[ $event == Stop || $event == Notification ]]; then
			printf '%s' "$input" | "${BASH_SOURCE[0]%/*}/claude-notify.sh"
		fi
		return 0
	fi
	IFS='|' read -r registered state < <(tmux display -p -t "$pane" '#{@claude}|#{@claude_state}')
	if [[ $event == SessionEnd ]]; then
		for opt in @claude @claude_state @claude_waiting_since @claude_seen @claude_notify_id; do
			tmux set -pu -t "$pane" "$opt"
		done
		tmux refresh-client -S
		return 0
	fi
	if [[ $registered != 1 ]]; then tmux set -p -t "$pane" @claude 1; fi
	case $event in
	SessionStart) tmux set -p -t "$pane" @claude_state running ;;
	UserPromptSubmit)
		tmux set -p -t "$pane" @claude_state running
		close_notification "$pane"
		;;
	PreToolUse | PostToolUse)
		[[ $state == waiting ]] || return 0
		tmux set -p -t "$pane" @claude_state running
		;;
	Stop | Notification)
		printf -v now '%(%s)T' -1
		tmux set -p -t "$pane" @claude_state waiting
		tmux set -p -t "$pane" @claude_waiting_since "$now"
		tmux refresh-client -S
		printf '%s' "$input" | "${BASH_SOURCE[0]%/*}/claude-notify.sh"
		return 0
		;;
	esac
	tmux refresh-client -S
}

main() {
	case ${1:-} in
	hook) hook || true ;;
	seen)
		tmux set -p -t "${2:?pane id}" @claude_seen "$(date +%s)"
		close_notification "$2" || true
		;;
	next-waiting) cycle 1 < <(ids_waiting) ;;
	prev-waiting) cycle -1 < <(ids_waiting) ;;
	next) cycle 1 < <(ids_all) ;;
	prev) cycle -1 < <(ids_all) ;;
	back) back ;;
	focus) focus "${2:?pane id}" ;;
	count) count ;;
	pick) pick ;;
	*)
		echo "usage: ${0##*/} hook|seen|next-waiting|prev-waiting|next|prev|back|focus|count|pick" >&2
		return 1
		;;
	esac
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "$@"
fi
