# shellcheck shell=bash
# herdr-app backend for `seatmate-nv`: terminals of the herdr desktop app, driven through `hc` (the herdr-core CLI).
# Sourced by `seatmate-nv`; do not run directly. The functions are the ones listed at the top of scripts/mux/tmux.sh.
# A pane is a herdr-core terminal (`t20`), and a window is the app tab it is shown in (label `herdr.tab`).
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

# Asks hc instead of caching: the terminal may have been moved to another tab, and seatmate-nv calls this first to
# find out whether herdr-core is reachable at all.
mux_window() {
	local out
	if ! out=$(hc get --json "$HC_TERMINAL_ID" 2>&1); then
		echo "$out" >&2
		return 1
	fi
	herdr_app_tab "$HC_TERMINAL_ID" || {
		echo "terminal $HC_TERMINAL_ID is not shown in a herdr-app tab" >&2
		return 1
	}
}

mux_list_panes() {
	local tab
	tab=$(mux_window) || return 1
	nvim --clean -l "$SCRIPT_DIR/mux/herdr-app.lua" list-panes "$tab"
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
