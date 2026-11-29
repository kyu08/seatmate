#!/usr/bin/env bash
# End-to-end tests for seatmate-nv. Starts a private tmux server with an "agent" pane and an nvim pane, then drives
# nvim through seatmate-nv exactly as the skill does.
#
# usage: tests/run.sh <picker>    picker: none | telescope | fzf-lua | snacks
# Run tests/setup.sh first to clone the picker plugins.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PICKER=${1:-none}
NV="$ROOT/bin/seatmate-nv"
FIXTURE="$ROOT/tests/fixtures/sample.go"
INIT="$ROOT/tests/init/$PICKER.lua"
[ -f "$INIT" ] || {
	echo "unknown picker: $PICKER" >&2
	exit 2
}

WORK=$(mktemp -d)
SERVER="seatmate-test-$$"
export XDG_CACHE_HOME="$WORK/cache"
export SEATMATE_CONFIG_DIR="$WORK/config"
export NV_KEY_DELAY=0.02 NV_TYPE_DELAY=0.02

tm() { tmux -L "$SERVER" -f /dev/null "$@"; }

NVIM_PANE=""
cleanup() {
	local rc=$?
	# On failure or timeout, show what the user would have seen in the nvim pane
	if [ "$rc" -ne 0 ] && [ -n "$NVIM_PANE" ]; then
		echo "--- nvim pane at exit (status $rc)"
		tm capture-pane -p -t "$NVIM_PANE" 2>/dev/null | tail -25 || true
	fi
	tm kill-server 2>/dev/null || true
	rm -rf "$WORK"
}
trap cleanup EXIT
# `timeout` in CI sends TERM; exit so the EXIT trap prints the pane
trap 'echo "--- terminated"; exit 124' TERM INT
step() { echo "-- $*"; }

PASS=0
FAIL=0
pass() {
	PASS=$((PASS + 1))
	echo "ok   $1"
}
fail() {
	FAIL=$((FAIL + 1))
	echo "FAIL $1"
	[ -n "${2:-}" ] && printf '     %s\n' "$2"
	return 0
}
# expect <name> <command...>: the command succeeds; prints the nvim state on failure
expect() {
	local name=$1
	shift
	if "$@" >/dev/null 2>&1; then pass "$name"; else fail "$name" "$("$NV" state)"; fi
}
# check <name> <haystack> <needle>
check() {
	if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "expected to contain: $3 | got: ${2:0:300}"; fi
}

# The agent pane is a plain shell; seatmate-nv runs from this script but pretends to be inside it via TMUX/TMUX_PANE
tm new-session -d -s t -x 220 -y 20 -c "$ROOT" "sh"
AGENT=$(tm display-message -p -t t '#{pane_id}')
NVIM_PANE=$(tm split-window -h -P -F '#{pane_id}' -t t -c "$ROOT" "nvim -u '$INIT' '$FIXTURE'")
TMUX="$(tm display-message -p '#{socket_path}'),$(tm display-message -p '#{pid}'),0"
export TMUX
export TMUX_PANE="$AGENT"
# Running the tests from a herdr pane would otherwise pick the herdr backend
export NV_MUX=tmux
# Most steps check the picker and action-table path; step 12 checks the default (navigation: direct)
export NV_NAVIGATION=human

echo "# picker=$PICKER nvim=$(nvim --version | head -1)"

# 1. connect: wait until nvim has started and created its socket
step "1. connect: wait until nvim has started and created its socket"
out=""
for _ in $(seq 1 50); do
	if out=$("$NV" connect 2>&1); then break; fi
	# nvim is up but blocked (e.g. a startup error waiting for ENTER): retrying will not help
	[[ "$out" == *"did not answer"* ]] && break
	sleep 0.2
done
check "connect finds the nvim pane" "$out" "pane=$NVIM_PANE"
if [[ "$out" != *"pane=$NVIM_PANE"* ]]; then
	# Nothing else can pass without a connection; show what nvim and the socket directories look like
	echo "--- nvim pane"
	tm capture-pane -p -t "$NVIM_PANE" | head -20
	echo "--- processes"
	ps -o pid,ppid,command -p "$(tm display-message -p -t "$NVIM_PANE" '#{pane_pid}')" 2>&1 || true
	pgrep -a nvim || true
	echo "--- sockets"
	find "${XDG_RUNTIME_DIR:-/nonexistent}" "${TMPDIR:-/tmp}" /tmp -maxdepth 3 -name 'nvim*' 2>/dev/null || true
	exit 1
fi

# 2. state
step "2. state"
st=$("$NV" state)
check "state reports the file" "$st" 'sample.go"'
check "state reports normal mode" "$st" '"mode":"n"'
check "state reports the width left for code" "$st" '"width":'

# 3. keys
step "3. keys"
"$NV" keys ':11<CR>'
expect "keys moves the cursor" "$NV" wait 'line:11' 3

# 4. jump with \zs lands on the word
step "4. jump with \zs lands on the word"
st=$("$NV" jump 'func (c \*Calculator) \zsSub' 'Sub' 2>&1) || true
check "jump lands on the word" "$st" '"cword":"Sub"'
check "jump lands on the line" "$st" '"line":17'

# 5. jump fails loudly on a missing pattern
step "5. jump fails loudly on a missing pattern"
if "$NV" jump 'NoSuchThing' >/dev/null 2>&1; then fail "jump reports a missing pattern"; else pass "jump reports a missing pattern"; fi
"$NV" reset

# 6. go waits for the jump and returns the state
step "6. go waits for the jump and returns the state"
st=$("$NV" go 'G' 2>&1) || true
check "go G reaches the last line" "$st" '"line":32'
st=$("$NV" go '<C-o>' 2>&1) || true
check "go <C-o> jumps back" "$st" '"line":17'

# 7. annotate scrolls, highlights and notes; clear removes everything
step "7. annotate scrolls, highlights and notes; clear removes everything"
count_marks() {
	"$NV" expr "luaeval('#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace(\"seatmate\"), 0, -1, {})')"
}
"$NV" annotate '1-2' '1:package line' >/dev/null
# 2 signs for the range and the callout; the note's one-line range is inside 1-2, so it adds no ▶
check "annotate adds highlights and a note" "$(count_marks)" "3"
st=$("$NV" state)
check "annotate scrolls the lines into view" "$st" '"visible":[1,'
"$NV" clear
check "clear removes all annotations" "$(count_marks)" "0"
# Scrolling an off-screen range into view must not move the cursor: the next `go` jumps from it
"$NV" go 'G' >/dev/null
"$NV" jump 'func (c \*Calculator) \zsSub' 'Sub' >/dev/null
st=$("$NV" annotate '1-3')
check "annotate keeps the cursor line" "$st" '"line":17'
check "annotate keeps the word under the cursor" "$st" '"cword":"Sub"'
check "annotate shows the off-screen range" "$st" '"visible":[1,'
"$NV" clear
# Ranges that cannot all be shown are reported, so the agent knows what the user cannot see
out=$("$NV" annotate '1-3' '30:far away' 2>&1 >/dev/null)
check "annotate reports off-screen notes" "$out" "offscreen: "
check "annotate names the hidden note line" "$out" "30 (note)"
"$NV" clear
# Notes are callouts: a rounded box on virtual lines under the code line, wrapped to the window
callout_info() {
	"$NV" expr "luaeval('dofile(\"$ROOT/tests/callout_info.lua\")')"
}
"$NV" annotate '27:short' >/dev/null
read -r n rows top bottom widest usable order <<<"$(callout_info)"
check "a note becomes one callout" "$n" "1"
check "a short callout is a top border, one text row and a bottom border" "$rows" "3"
check "a callout starts with a rounded top border" "$top" "╭"
check "a callout ends with a rounded bottom border" "$bottom" "╰"
long=$(printf 'callouts wrap long explanations at word boundaries %.0s' $(seq 1 8))
"$NV" annotate "27:$long" >/dev/null
read -r n rows top bottom widest usable order <<<"$(callout_info)"
if [ "$rows" -gt 4 ] && [ "$widest" -le "$usable" ]; then
	pass "a long callout wraps within the window ($rows rows, widest $widest of $usable)"
else
	fail "a long callout wraps within the window" "rows=$rows widest=$widest usable=$usable"
fi
"$NV" annotate '27:first paragraph\nsecond paragraph' >/dev/null
read -r n rows top bottom widest usable order <<<"$(callout_info)"
check "\\n in a note starts a new line in the callout" "$rows" "4"
# Several notes are numbered in the order they are passed (reading order), not in line order
"$NV" annotate '27:read this first' '11:then this' '18:and this last' >/dev/null
read -r n rows top bottom widest usable order <<<"$(callout_info)"
check "callouts are numbered in argument order" "$order" "1@27,2@11,3@18"
check "a single note has no number" "$( "$NV" annotate '27:alone' >/dev/null; callout_info | awk '{print $7}')" "-"
# A note can carry its own range: a bracket for the range, the callout under its last line
sign_info() {
	"$NV" expr "luaeval('dofile(\"$ROOT/tests/sign_info.lua\")')"
}
"$NV" annotate '14-17:the struct being decoded' '23:the hand-off' >/dev/null
read -r n rows top bottom widest usable order <<<"$(callout_info)"
check "a ranged note's callout sits under the last line of its range" "$order" "1@17,2@23"
check "each note gets its own bracket" "$(sign_info)" "14┌,15│,16│,17└,23▶"
# Every multi-line range is a closed bracket ┌ │ └, also when a callout hangs under its last line; only a
# single-line range outside any multi-line one gets ▶. Adjacent ranges keep their own └ and ┌
"$NV" annotate '1-6:first' '7-13:second' '14:third' >/dev/null
check "adjacent ranges and a single line keep their own brackets" "$(sign_info)" "1┌,2│,3│,4│,5│,6└,7┌,8│,9│,10│,11│,12│,13└,14▶"
"$NV" annotate '6-13' '6:on the first line' '13:on the last line' >/dev/null
check "one-line notes on a range's ends do not break its bracket" "$(sign_info)" "6┌,7│,8│,9│,10│,11│,12│,13└"
"$NV" annotate '11-14' '13-15' >/dev/null
check "overlapping ranges show all their starts and ends" "$(sign_info)" "11┌,12│,13┌,14└,15└"
# annotate reports which code each note landed on, in reading order, in the state and on stderr
out=$("$NV" annotate '17-20:the Sub method' '11:the Add signature' 2>&1)
check "state lists the anchors with the code text" "$out" '"anchors":[{'
check "an anchor shows the first line of its range" "$out" 'func (c *Calculator) Sub(n int) int {'
check "anchors are in reading order" "$out" 'notes: 1 → 17-20: func (c *Calculator) Sub(n int) int {; 2 → 11: func (c *Calculator) Add(n int) int {'
"$NV" clear
check "clear removes the anchors" "$("$NV" state)" '"anchors":null' 
"$NV" clear
# Callouts take rows: a range that fits on its own may not fit with them, and annotate still reports it
"$NV" clear
out=$("$NV" annotate '1-3' "30:$long" 2>&1 >/dev/null)
check "annotate reports a callout line that is off screen" "$out" "30 (note)"
"$NV" clear

# 8. keymaps
step "8. keymaps"
km=$("$NV" keymaps)
check "keymaps reports the leader" "$km" "leader: <Space>"
if [ "$PICKER" = "none" ]; then
	check "keymaps reports no picker" "$km" "pickers installed: "$'\n'
else
	check "keymaps reports the installed picker" "$km" "pickers installed: $PICKER"
	check "keymaps lists the find-file mapping" "$km" "<leader>ff"
fi

# 9. action cache and user instructions
step "9. action cache and user instructions"
out=$("$NV" actions)
check "actions is missing before saving" "$out" "MISSING"
check "actions creates a missing config.yaml" "$out" "created: $SEATMATE_CONFIG_DIR/config.yaml"
check "actions creates a missing instructions.md" "$out" "created: $SEATMATE_CONFIG_DIR/instructions.md"
check "config.yaml links to the defaults" "$(cat "$SEATMATE_CONFIG_DIR/config.yaml")" "docs/config/config.yaml"
check "instructions.md links to the examples" "$(cat "$SEATMATE_CONFIG_DIR/instructions.md")" "docs/config/instructions.md"
# docs/config/config.yaml lists the defaults; it must say the same as seatmate-nv
mkdir -p "$WORK/defaults" && cp "$ROOT/docs/config/config.yaml" "$ROOT/docs/config/instructions.md" "$WORK/defaults/"
out=$(SEATMATE_CONFIG_DIR="$WORK/defaults" NV_NAVIGATION='' NV_KEY_DELAY='' NV_TYPE_DELAY='' "$NV" actions)
check "docs/config/config.yaml matches the defaults" "$out" "navigation: direct, typing_speed: fast (key_delay 0.04, type_delay 0.015), overview: false"
check "defaults without the file" "$(SEATMATE_CONFIG_DIR="$WORK/empty" NV_NAVIGATION='' NV_KEY_DELAY='' NV_TYPE_DELAY='' "$NV" actions)" "navigation: direct, typing_speed: fast (key_delay 0.04, type_delay 0.015), overview: false"
out=$("$NV" actions)
if [[ "$out" == *"created:"* ]]; then fail "actions creates the file only once" "$out"; else pass "actions creates the file only once"; fi
"$NV" actions-save 'find_file: <leader>ff' >/dev/null
check "actions returns the saved table" "$("$NV" actions)" "find_file: <leader>ff"
printf 'Always show tests too.\n' >"$SEATMATE_CONFIG_DIR/instructions.md"
check "actions appends user instructions" "$("$NV" actions)" "Always show tests too."
# config.yaml: top-level settings, a map one level down, quotes and comments; instructions.md is never parsed
printf '# comment\ntyping_speed: slow   # slower\nkey_delay: "0.02"\nkeymaps:\n  find_file: <leader>fy\n' >"$SEATMATE_CONFIG_DIR/config.yaml"
printf 'navigation: human\n' >>"$SEATMATE_CONFIG_DIR/instructions.md"
out=$(NV_NAVIGATION='' NV_KEY_DELAY='' NV_TYPE_DELAY='' "$NV" actions)
check "config.yaml sets typing_speed" "$out" "typing_speed: slow"
check "key_delay in config.yaml wins over typing_speed" "$out" "key_delay 0.02, type_delay 0.12"
check "a kv line in instructions.md is not a setting" "$out" "navigation: direct"
check "actions prints config.yaml" "$out" "find_file: <leader>fy"
printf 'overview: true\n' >"$SEATMATE_CONFIG_DIR/config.yaml"
check "config.yaml turns the overview on" "$("$NV" actions)" "overview: true"
check "NV_OVERVIEW wins over config.yaml" "$(NV_OVERVIEW=false "$NV" actions)" "overview: false"
printf 'overview: yes\n' >"$SEATMATE_CONFIG_DIR/config.yaml"
check "an invalid overview falls back to false" "$("$NV" actions)" "overview: false"
printf 'key_delay: 0.02\n' >"$SEATMATE_CONFIG_DIR/config.yaml"

# 10. picker detection
step "10. picker detection"
case "$PICKER" in
none)
	"$NV" keys ':copen<CR>'
	expect "quickfix counts as a picker" "$NV" wait 'picker' 3
	"$NV" keys ':cclose<CR>'
	# The cached table (step 9) has a find_file key, but no picker is installed to answer it
	out=$("$NV" open 'run.sh' 'tests/run.sh' 2>&1) || true
	check "open explains that no picker opened" "$out" "no picker opened"
	"$NV" reset
	;;
*)
	"$NV" keys '<leader>ff'
	expect "wait picker sees the picker open" "$NV" wait 'picker' 5
	check "state names the picker" "$("$NV" state)" "\"picker\":\"$PICKER\""
	"$NV" type 'sample'
	sleep 1
	check "screen shows the picker candidates" "$("$NV" screen)" "sample.go"
	"$NV" reset
	expect "reset closes the picker" "$NV" wait 'no-picker' 5
	# open: picker key from the cached action table (saved in step 9), type, check, <CR>
	st=$("$NV" open 'run.sh' 'tests/run.sh' 2>&1) || true
	check "open opens the expected file" "$st" 'run.sh"'
	check "open closes the picker" "$st" '"picker":null'
	"$NV" keys ':edit tests/fixtures/sample.go<CR>'
	expect "back on the fixture" "$NV" wait 'file:sample.go' 3
	# a wrong expectation stops before <CR> and leaves the picker open
	if out=$("$NV" open 'run.sh' 'no/such/file.go' 2>&1); then
		fail "open fails on an unexpected candidate"
	else
		check "open fails on an unexpected candidate" "$out" "does not contain 'no/such/file.go'"
	fi
	check "open leaves the picker open on a mismatch" "$("$NV" state)" "\"picker\":\"$PICKER\""
	"$NV" reset
	expect "reset closes the picker after a mismatch" "$NV" wait 'no-picker' 5
	# --key overrides the cached table
	st=$("$NV" open 'sample' 'fixtures/sample.go' --key '<leader>ff' 2>&1) || true
	check "open --key opens the file" "$st" 'sample.go"'
	;;
esac
check "back in normal mode" "$("$NV" state)" '"mode":"n"'

# 10a. notification floats: their text shows up in the state, so the agent sees what the user sees
step "10a. notification text in the state"
"$NV" expr "luaeval('(function() local b = vim.api.nvim_create_buf(false, true); vim.bo[b].filetype = \"notify\"; vim.api.nvim_buf_set_lines(b, 0, -1, false, {\"LSP: no definition found\"}); vim.api.nvim_open_win(b, false, {relative = \"editor\", row = 1, col = 1, width = 30, height = 1}); return 1 end)()')" >/dev/null
st=$("$NV" state)
check "state includes notification text" "$st" "no definition found"
check "state names the float filetype" "$st" '"filetype":"notify"'
"$NV" reset
check "no floats after reset" "$("$NV" state)" '"floats":null'

# 10b. route map: stays across reset, moves away from annotated lines, closes on map clear
step "10b. route map"
count_map_wins() {
	"$NV" expr "luaeval('#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == \"seatmate-map\" end, vim.api.nvim_list_wins())')"
}
"$NV" keys ':1<CR>'
"$NV" map 'Calculator' 2 'Calculator type' 'Calculator.Add' 'run' -- 'c.total'
st=$("$NV" state)
check "map reports the current step" "$st" '"step":2'
check "map is not counted as a float" "$st" '"float":false'
check "map opens one window" "$(count_map_wins)" "1"
"$NV" reset
check "reset keeps the map" "$(count_map_wins)" "1"
long_note=$(printf 'x%.0s' $(seq 1 150))
check "map moves off a long annotated line" "$("$NV" annotate '1' "1:$long_note")" '"corner":"bottom"'
"$NV" clear
"$NV" map clear
check "map clear closes it" "$(count_map_wins)" "0"
check "state has no map after clear" "$("$NV" state)" '"map":null'

# 10c. overview (step 0): a centred float, not counted as a float, kept by reset, closed by map / annotate / clear
step "10c. overview"
count_overview_wins() {
	"$NV" expr "luaeval('#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == \"seatmate-overview\" end, vim.api.nvim_list_wins())')"
}
"$NV" overview 'Calculator' 'Keeps a running total.' '' '  run → Add / Sub → total' '' 'Watch: both methods mutate the same receiver.'
st=$("$NV" state)
check "overview opens one window" "$(count_overview_wins)" "1"
check "state reports the overview" "$st" '"overview":true'
check "the overview is not counted as a float" "$st" '"float":false'
"$NV" reset
check "reset keeps the overview" "$(count_overview_wins)" "1"
"$NV" map 'Calculator' 1 'Add' 'Sub'
check "the first map closes the overview" "$(count_overview_wins)" "0"
"$NV" map clear
"$NV" overview 'Calculator' 'line'
"$NV" annotate '11:start' >/dev/null
check "annotate closes the overview" "$(count_overview_wins)" "0"
"$NV" clear
"$NV" overview 'Calculator' 'line'
"$NV" overview clear
check "overview clear closes it" "$(count_overview_wins)" "0"
check "state reports no overview" "$("$NV" state)" '"overview":false'
"$NV" map 'Calculator' 0 'Add' 'Sub'
"$NV" overview 'Calculator' 'line'
check "a step-0 map keeps the overview shown after it" "$(count_overview_wins)" "1"
"$NV" map 'Calculator' 1 'Add' 'Sub'
check "a step-1 map closes the overview" "$(count_overview_wins)" "0"
"$NV" map clear

# 10d. setup: one call for connect + actions + state, with a "preparing" notice until the tour shows something
step "10d. setup and the preparing notice"
count_preparing_wins() {
	"$NV" expr "luaeval('#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == \"seatmate-preparing\" end, vim.api.nvim_list_wins())')"
}
out=$("$NV" setup 2>&1)
check "setup connects" "$out" "connected: pane=$NVIM_PANE"
check "setup prints the action table section" "$out" "# actions"
check "setup prints the instructions status" "$out" "instructions"
check "setup prints the state" "$out" '"mode":"n"'
check "setup shows the preparing notice" "$(count_preparing_wins)" "1"
check "the preparing notice is not counted as a float" "$("$NV" state)" '"float":false'
"$NV" map 'Calculator' 0 'Add' 'Sub'
check "the route map ends the preparing notice" "$(count_preparing_wins)" "0"
"$NV" map clear
"$NV" setup >/dev/null 2>&1
"$NV" overview 'Calculator' 'line'
check "the overview ends the preparing notice" "$(count_preparing_wins)" "0"
"$NV" overview clear
"$NV" setup >/dev/null 2>&1
"$NV" annotate '11:start' >/dev/null
check "annotate ends the preparing notice" "$(count_preparing_wins)" "0"
"$NV" clear
"$NV" setup >/dev/null 2>&1
"$NV" reset
check "reset ends the preparing notice" "$(count_preparing_wins)" "0"
"$NV" setup --quiet >/dev/null 2>&1
check "setup --quiet shows no notice" "$(count_preparing_wins)" "0"

# setup moves nvim to the agent's repository when nvim was opened elsewhere (--quiet only reports it)
"$NV" expr "execute('cd $WORK')" >/dev/null
out=$("$NV" setup --quiet 2>&1)
check "setup --quiet reports a different nvim cwd" "$out" "differs from the agent's repository"
check "setup --quiet leaves nvim's cwd alone" "$("$NV" state)" "$(basename "$WORK")\""
out=$("$NV" setup 2>&1)
check "setup moves nvim to the agent's repository" "$out" "nvim cwd: changed from"
check "state reports the repository as nvim's cwd" "$("$NV" state)" "\"cwd\":"
check "nvim's cwd is the repository root" "$("$NV" state)" "$(basename "$ROOT")\""
"$NV" reset

# 10e. a sandbox that blocks the tmux socket gets a dedicated exit code and the exact fix, not "no nvim found"
step "10e. sandbox block"
FAKE_BIN="$WORK/fake-bin"
mkdir -p "$FAKE_BIN"
printf '#!/bin/sh\necho "error connecting to /private/tmp/tmux-501/default (Operation not permitted)" >&2\nexit 1\n' >"$FAKE_BIN/tmux"
chmod +x "$FAKE_BIN/tmux"
set +e
out=$(PATH="$FAKE_BIN:$PATH" CLAUDE_CONFIG_DIR="$WORK/claude" "$NV" setup 2>&1)
code=$?
set -e
check "a blocked tmux socket exits 3" "$code" "3"
check "the sandbox message names the settings file" "$out" "$WORK/claude/settings.json"
check "the sandbox message gives the exception to add" "$out" '"excludedCommands": ['
check "the sandbox message says not to retry outside" "$out" "Do not retry outside the sandbox"

# 11. several nvim panes: connect asks which one
step "11. several nvim panes: connect asks which one"
SECOND=$(tm split-window -v -P -F '#{pane_id}' -t "$NVIM_PANE" -c "$ROOT" "nvim -u '$INIT' '$FIXTURE'")
sleep 1.5
set +e
out=$("$NV" connect 2>&1)
code=$?
set -e
if [ "$code" -eq 2 ]; then pass "connect exits 2 with several nvim panes"; else fail "connect exits 2 with several nvim panes" "exit $code: $out"; fi
check "connect lists both panes" "$out" "pane id=$SECOND"
check "connect to a chosen pane" "$("$NV" connect "$SECOND" 2>&1)" "pane=$SECOND"

# 12. navigation: direct (the default): goto and open use :edit, and the action table is not needed
step "12. navigation: direct"
"$NV" connect "$NVIM_PANE" >/dev/null
check "actions says the table is not used" "$(NV_NAVIGATION=direct "$NV" actions)" "action table: not used"
check "actions shows the typing speed" "$(NV_NAVIGATION=direct "$NV" actions)" "typing_speed: fast"
st=$(NV_NAVIGATION=direct "$NV" goto 'tests/run.sh' 12 2>&1) || true
check "goto opens the file" "$st" 'run.sh"'
check "goto lands on the line" "$st" '"line":12'
st=$(NV_NAVIGATION=direct "$NV" open 'whatever' 'tests/fixtures/sample.go' 2>&1) || true
check "open opens the expected path without a picker" "$st" 'sample.go"'
check "open does not leave a picker" "$st" '"picker":null'
if out=$(NV_NAVIGATION=direct "$NV" goto 'no/such/file.go' 3 2>&1); then
	fail "goto fails on a missing file"
else
	check "goto fails on a missing file" "$out" "did not open no/such/file.go"
fi
"$NV" reset

echo "# $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
