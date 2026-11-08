# tmux
Selected when `$TMUX` is set. Implementation: `scripts/mux/tmux.sh`.

- Panes are looked up in the window that contains Claude Code's pane (`$TMUX_PANE`). Panes in other windows are ignored
- With several nvim panes, `seatmate-nv setup` (and `connect`) runs `tmux display-panes` so each pane shows its number for 5 seconds. Users answer with that number; `seatmate-nv setup` accepts either the number or the pane id (`%10`)
- `seatmate-nv screen` uses `tmux capture-pane`, so it returns the visible text only, without colours. Highlights and annotations do not show up in it; use `seatmate-nv state` to check positions
- Keys are sent with `tmux send-keys`. If the user's tmux prefix key is sent as part of a sequence (e.g. `<C-b>` with the default prefix), tmux takes it and nvim never sees it. Avoid sending the prefix; ask the user for it if an action needs that key

## Adding another multiplexer
1. Copy `scripts/mux/tmux.sh` to `scripts/mux/<name>.sh` and implement the same functions (the list is at the top of `tmux.sh`)
2. Add its detection to `load_mux` in `scripts/seatmate-nv` (one `if` on an environment variable the multiplexer sets)
3. Add `references/mux/<name>.md` with its quirks
