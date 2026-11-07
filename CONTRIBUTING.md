# Contributing

## Contents
- [Tests](#tests)
- [Layout](#layout)
- [Adding a multiplexer, picker or editor](#adding-a-multiplexer-picker-or-editor)
- [Recording the demo](#recording-the-demo)

## Tests
```sh
tests/setup.sh            # clone picker plugins into .test-plugins/
tests/run.sh none         # or telescope, fzf-lua, snacks
```

`tests/run.sh` starts its own tmux server, opens a fixture file in Neovim with a minimal config, and drives it through `seatmate-nv` the way the skill does. CI runs it for every picker on Neovim 0.10 and stable, plus shellcheck.

## Layout
- `skills/seatmate/SKILL.md`: what the agent follows
- `skills/seatmate/scripts/seatmate-nv`: the command the agent runs; `guide.lua` runs inside Neovim over RPC
- `skills/seatmate/scripts/mux/`: one file per terminal multiplexer
- `skills/seatmate/references/`: pickers, multiplexers and agent-specific notes, read on demand
- `bin/seatmate-nv`: entry point on PATH for plugin installs and manual links
- `.claude-plugin/`: Claude Code plugin and marketplace manifests
- `docs/demo/`: the demo app, its Neovim config and the recording scripts

## Adding a multiplexer, picker or editor
- Multiplexer: copy `scripts/mux/tmux.sh`, implement the same functions, add detection to `load_mux` in `seatmate-nv`, and write `references/mux/<name>.md`
- Picker: add its filetypes and module to the tables at the top of `guide.lua`, its selection to `picker_selection`, and its commands to `references/pickers.md`
- Editor: not designed yet. Open an issue first

## Recording the demo
The README GIF should show a real agent next to the editor:

```sh
docs/demo/setup.sh        # clone the demo plugins (kanagawa, noice, nui, nvim-treesitter) and the Go parser
docs/demo/stage.sh        # tmux: claude on the left, the demo nvim on the right, in docs/demo/app
```

`stage.sh` prints a prompt to paste into the agent. Record the window with any screen recorder and save it as `docs/images/demo.gif`.

`docs/demo/record.py` produces an nvim-only placeholder without an agent: it drives the same tour with `seatmate-nv`, captures the pane with `tmux capture-pane -e` and renders the frames to `docs/images/demo.gif` and `docs/images/tour.png` (needs gopls, rsvg-convert and ffmpeg).
