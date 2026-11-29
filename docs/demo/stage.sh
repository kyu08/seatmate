#!/usr/bin/env bash
# Sets up the side-by-side README recording: a coding agent (Claude Code by default) on the left and the demo nvim
# on the right, both in docs/demo/app. Start your screen recorder, paste the suggested prompt into the agent, and
# say "next" at each step. The result replaces static/demo.mp4 (see CONTRIBUTING.md).
#
# usage: docs/demo/stage.sh
# env:   SEATMATE_STAGE_SESSION  tmux session name (default: seatmate-stage)
#        SEATMATE_AGENT          command for the left pane (default: claude)
#        STAGE_COLS / STAGE_ROWS size of the session when created outside tmux (default: 200x50)
# needs: docs/demo/setup.sh run once, the seatmate skill installed for the agent, and `seatmate-nv` allowed to run
#        outside the agent's sandbox (see INSTALL.md)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP="$ROOT/docs/demo/app"
SESSION="${SEATMATE_STAGE_SESSION:-seatmate-stage}"
AGENT="${SEATMATE_AGENT:-claude}"
PROMPT="Walk me through how signup reaches the database in nvim"

if [ ! -d "$ROOT/.test-plugins/kanagawa.nvim" ]; then
	echo "Run docs/demo/setup.sh first (it clones the plugins the demo nvim uses)." >&2
	exit 1
fi
if tmux has-session -t "=$SESSION" 2>/dev/null; then
	echo "tmux session '$SESSION' already exists. Attach with: tmux attach -t $SESSION" >&2
	echo "or remove it first: tmux kill-session -t $SESSION" >&2
	exit 1
fi

tmux new-session -d -s "$SESSION" -x "${STAGE_COLS:-200}" -y "${STAGE_ROWS:-50}" -c "$APP" "$AGENT"
tmux split-window -h -l 55% -t "=$SESSION:" -c "$APP" "nvim -u '$ROOT/docs/demo/init.lua' handler.go"
tmux select-pane -t "=$SESSION:.0"

cat <<EOF
Stage ready in tmux session '$SESSION': $AGENT on the left, nvim on the right (cwd: $APP).

1. Start your screen recorder on that window
2. Paste this into the agent:

   $PROMPT

3. Say "next" after each step until the tour ends
EOF

if [ -n "${TMUX:-}" ]; then
	tmux switch-client -t "=$SESSION"
else
	exec tmux attach -t "=$SESSION"
fi
