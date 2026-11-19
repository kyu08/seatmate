# herdr-app
The herdr desktop app. Its terminals run in herdr-core and are driven with `hc`, not with the `herdr` CLI of the herdr TUI (`references/mux/herdr.md`). Selected when `$HC_TERMINAL_ID` is set and neither tmux nor the herdr TUI is. Implementation: `scripts/mux/herdr-app.sh`, with `scripts/mux/herdr-app.lua` parsing `hc`'s JSON through `nvim -l`.

- Panes are the terminals shown in the same app tab as Claude Code's terminal (the label `herdr.tab` from `hc get`). Terminals in other tabs are ignored
- A pane is named by its terminal address (`t20`). herdr-app has no pane numbers and nothing like `tmux display-panes`, so with several nvim panes, `seatmate-nv setup` lists the addresses with nothing shown on screen. Tell the user which file or directory each one has open (`hc get <address>` shows the cwd) and ask which one to use
- Keys are sent with `nvim --remote-send` (nvim's own input API, the one GUI front ends use), not through herdr-core. `hc keys` only knows named keys: it cannot type `:`, `(`, `_`, `$`, `<` or non-ASCII text. nvim handles the keys the same way as typed ones
- `seatmate-nv screen` uses `hc read`, so it returns the visible text only, without colours. Use `seatmate-nv state` to check positions
