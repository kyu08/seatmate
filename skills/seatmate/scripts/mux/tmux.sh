# shellcheck shell=bash
# tmux backend for `seatmate-nv`. Sourced by `seatmate-nv`; do not run directly.
#
# Every backend in scripts/mux/ defines the same functions:
#   mux_detect                 exit 0 when `seatmate-nv` runs inside this multiplexer
#   mux_self_pane              id of the pane Claude Code runs in
#   mux_window                 id of the window that pane belongs to
#   mux_list_panes             one "<pane id> <pid> <pane index> <command>" line per pane in that window
#   mux_pane_alive <pane>      exit 0 when the pane still exists
#   mux_send_special <pane> <name>
#                              send one special key written in Vim notation without brackets (CR, Esc, C-o, ...).
#                              exit 1 when the key is unknown, so `seatmate-nv` can send it literally instead
#   mux_send_literal <pane> <text>
#                              send text as typed, without interpreting key names
#   mux_capture <pane>         print what the pane currently shows
#   mux_show_pane_numbers      briefly show pane numbers on screen so the user can tell panes apart
#
# A backend may also define:
#   mux_pane_line <pane>       the line mux_list_panes prints, for a pane outside that list. `seatmate-nv setup '<pane>'`
#                              uses it when the named pane is not in the list (herdr-app, whose agent terminal may be
#                              shown in no tab)

mux_detect() {
	[ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ]
}

mux_self_pane() {
	echo "$TMUX_PANE"
}

mux_window() {
	tmux display-message -p -t "$TMUX_PANE" '#{window_id}'
}

mux_list_panes() {
	tmux list-panes -t "$(mux_window)" -F '#{pane_id} #{pane_pid} #{pane_index} #{pane_current_command}'
}

mux_pane_alive() {
	tmux display-message -p -t "$1" '#{pane_id}' >/dev/null 2>&1
}

mux_send_special() {
	local pane=$1 name key
	name=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')
	case "$name" in
	cr | enter | return) key=Enter ;;
	esc) key=Escape ;;
	space) key=Space ;;
	tab) key=Tab ;;
	s-tab) key=BTab ;;
	bs) key=BSpace ;;
	up) key=Up ;;
	down) key=Down ;;
	left) key=Left ;;
	right) key=Right ;;
	lt) key='<' ;;
	c-?) key="C-${name:2:1}" ;;
	m-? | a-?) key="M-${name:2:1}" ;;
	*) return 1 ;;
	esac
	tmux send-keys -t "$pane" "$key"
}

mux_send_literal() {
	tmux send-keys -t "$1" -l "$2"
}

mux_capture() {
	tmux capture-pane -p -t "$1"
}

mux_show_pane_numbers() {
	tmux display-panes -d 5000 -t "$TMUX_PANE" 2>/dev/null || true
}
