# herdr
The herdr TUI. For terminals of the herdr desktop app, see `references/mux/herdr-app.md`. Selected when `$HERDR_ENV` is `1` (with `$TERM_PROGRAM` set to `herdr` when tmux is also present). Implementation: `scripts/mux/herdr.sh`, with `scripts/mux/herdr.lua` parsing herdr's JSON through `nvim -l`.

- Panes are looked up in the tab that contains Claude Code's pane (`$HERDR_PANE_ID`). Panes in other tabs and workspaces are ignored
- Pane ids look like `w1:p2`. herdr has no per-tab pane number, so the number after `p` (`2`) stands in for one. `seatmate-nv setup` accepts either
- With several nvim panes, `seatmate-nv setup` (and `connect`) labels each other pane in the tab `seatmate: pane <number>` for 5 seconds, then restores the previous labels. The label shows on the pane's top border
- `seatmate-nv screen` uses `herdr pane read --source visible`, so it returns the visible text only, without colours. Use `seatmate-nv state` to check positions
- Keys are sent with `herdr pane send-keys` and `herdr pane send-text`, which write to the pane directly. herdr's own keybindings do not intercept them
