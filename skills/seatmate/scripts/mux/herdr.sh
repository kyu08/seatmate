# shellcheck shell=bash
# herdr backend for `seatmate-nv`. Sourced by `seatmate-nv`; do not run directly.
# The functions are the ones listed at the top of scripts/mux/tmux.sh. herdr calls a window a tab.
# Commands whose answer has to be parsed out of herdr's JSON go through scripts/mux/herdr.lua.

herdr_lua() {
	nvim --clean -l "$SCRIPT_DIR/mux/herdr.lua" "$@"
}

mux_detect() {
	[ "${HERDR_ENV:-}" = 1 ] && [ -n "${HERDR_PANE_ID:-}" ]
}

mux_self_pane() {
	echo "$HERDR_PANE_ID"
}

# Asks herdr instead of reading $HERDR_TAB_ID: the pane may have been moved to another tab since the agent started,
# and seatmate-nv calls this first to find out whether herdr is reachable at all.
# Tab ids restart at w1:t1 in every herdr session, so the session name is part of the id.
mux_window() {
	local out tab
	out=$(herdr pane get "$HERDR_PANE_ID") || return 1
	tab=$(sed -n 's/.*"tab_id":"\([^"]*\)".*/\1/p' <<<"$out")
	[ -n "$tab" ] || return 1
	echo "${HERDR_SESSION:-default}/$tab"
}

mux_list_panes() {
	local win
	win=$(mux_window) || return 1
	herdr_lua list-panes "${win#*/}"
}

mux_pane_alive() {
	herdr pane get "$1" >/dev/null 2>&1
}

mux_send_special() {
	local pane=$1 name key
	name=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')
	case "$name" in
	cr | enter | return) key=enter ;;
	esc) key=esc ;;
	space) key=space ;;
	tab) key=tab ;;
	s-tab) key=shift+tab ;;
	bs) key=backspace ;;
	up | down | left | right) key=$name ;;
	lt)
		herdr pane send-text "$pane" '<' >/dev/null
		return
		;;
	c-?) key="ctrl+${name:2:1}" ;;
	m-? | a-?) key="alt+${name:2:1}" ;;
	*) return 1 ;;
	esac
	herdr pane send-keys "$pane" "$key" >/dev/null
}

# herdr passes the text through as is, even when it starts with "-"
mux_send_literal() {
	herdr pane send-text "$1" "$2" >/dev/null
}

mux_capture() {
	herdr pane read "$1" --source visible
}

# herdr has no overlay like `tmux display-panes`, so label the panes for 5 seconds instead.
# Runs in the background: seatmate-nv prints the list and exits while the labels are still up.
mux_show_pane_numbers() {
	local win
	win=$(mux_window) || return 0
	herdr_lua show-numbers "${win#*/}" "$HERDR_PANE_ID" 5 >/dev/null 2>&1 &
}
