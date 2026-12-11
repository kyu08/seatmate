# shellcheck shell=bash
# herdr-app backend for `seatmate-nv`: terminals of the herdr desktop app, driven through `hc` (the herdr-core CLI).
# Sourced by `seatmate-nv`; do not run directly. The functions are the ones listed at the top of scripts/mux/tmux.sh.
# A pane is a herdr-core terminal (`t20`), and a window is the app tab it is shown in (label `herdr.tab`).
# Claude Code's terminal may be shown in no tab: the claude-chat mod parks it (`terminal.park`) and draws the
# conversation in its own pane. Such a terminal has no `herdr.tab` label. Its window is then named after the terminal
# itself, and its panes are the terminals of the tab the user is looking at.
#
# Keys go to nvim with `nvim --remote-send` (nvim_input, the API GUI front ends type with) instead of `hc keys`:
# `hc keys` only knows named keys, so it cannot type `:`, `(`, `_`, `<`, `$`, uppercase symbols or non-ASCII text,
# and `hc send` always presses Enter after the text. nvim handles the keys exactly as if the user had typed them.

herdr_app_tab() {
	local out tab
	out=$(hc get --json "$1") || return 1
	tab=$(sed -n 's/.*"herdr\.tab":"\([^"]*\)".*/\1/p' <<<"$out")
	[ -n "$tab" ] || return 1
	echo "$tab"
}

mux_detect() {
	[ -n "${HC_TERMINAL_ID:-}" ]
}

mux_self_pane() {
	echo "$HC_TERMINAL_ID"
}

herdr_app_lua() {
	nvim --clean -l "$SCRIPT_DIR/mux/herdr-app.lua" "$@"
}

# Asks hc instead of caching: the terminal may have been moved to another tab, and seatmate-nv calls this first to
# find out whether herdr-core is reachable at all.
# A parked terminal gets an id of its own instead of the tab the user is looking at: seatmate-nv names the file that
# remembers the nvim after the window, and the connection should stay when the user switches tabs.
mux_window() {
	local out
	if ! out=$(hc get --json "$HC_TERMINAL_ID" 2>&1); then
		echo "$out" >&2
		return 1
	fi
	herdr_app_tab "$HC_TERMINAL_ID" || echo "parked-$HC_TERMINAL_ID"
}

mux_list_panes() {
	local win tab where out
	win=$(mux_window) || return 1
	if [ "$win" = "parked-$HC_TERMINAL_ID" ]; then
		if ! out=$(herdr_app_lua active-tab 2>&1); then
			echo "terminal $HC_TERMINAL_ID is not shown in a herdr-app tab, and the tab the user is looking at" \
				"could not be read with the herdr-app CLI: $out" >&2
			echo "Name the nvim terminal instead: seatmate-nv setup '<terminal>' (hc ls lists the terminals)" >&2
			return 1
		fi
		read -r tab where <<<"$out"
		# Tells the agent which tab was searched: the user may be looking at another tab than the one they meant
		echo "terminal $HC_TERMINAL_ID is not shown in a herdr-app tab; searching the tab the user is looking at: $where" >&2
		win=$tab
	fi
	herdr_app_lua list-panes "$win"
}

# A terminal named with `seatmate-nv setup '<terminal>'` that mux_list_panes does not list, such as the nvim of the
# tab Claude Code's parked terminal was started in while the user is looking at another tab.
mux_pane_line() {
	herdr_app_lua pane "$1"
}

mux_pane_alive() {
	hc get --json "$1" 2>/dev/null | grep -q '"state":"live"'
}

remote_send() {
	nvim --server "$SOCK" --remote-send "$1"
}

mux_send_special() {
	local name
	name=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')
	case "$name" in
	cr | enter | return | esc | space | tab | s-tab | bs | up | down | left | right | lt | c-? | m-? | a-?) ;;
	*) return 1 ;;
	esac
	remote_send "<$2>"
}

mux_send_literal() {
	remote_send "${2//</<lt>}"
}

mux_capture() {
	hc read "$1"
}

# herdr-app has no way to show a number on a terminal. The list printed by `seatmate-nv connect` has the addresses
# (`t20`) and the commands; ask the user with those.
mux_show_pane_numbers() {
	:
}
