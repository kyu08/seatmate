# Contributing
Thank you for your interest in seatmate.

Bug reports, feature requests, and questions are welcome. Please open an [issue](https://github.com/kyu08/seatmate/issues).
Pull requests from outside contributors are not accepted. If you have a fix or an idea, please describe it in an issue instead.
AI tools have made it easier to create and submit malicious pull requests. This does not mean that every external pull request is malicious, but determining whether one contains malicious changes takes significant time and effort. As maintainers, we have chosen not to take on that review burden, so we do not accept external pull requests. We appreciate your willingness to contribute and hope you understand this decision.

When reporting a bug, please include:

- Neovim version (`nvim --version`)
- tmux version (`tmux -V`), herdr version (`herdr --version`) or herdr-core version (`hc --version`)
- Your coding agent and its version (e.g. `claude --version`, `codex --version`)
- OS (e.g. `uname -a`, or `sw_vers` on macOS)
- bash version (`bash --version`)
- The picker plugin you use (telescope / fzf-lua / snacks.picker / mini.pick / none)
- The error message or `seatmate-nv state` output, if any

# Development (for maintainers)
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
- Editor: not designed yet

## Recording the demo
The README video (`static/demo.mp4`) shows a real agent next to the editor:

```sh
docs/demo/setup.sh        # clone the demo plugins (kanagawa, noice, nui, nvim-treesitter) and the Go parser
docs/demo/stage.sh        # tmux: claude on the left, the demo nvim on the right, in docs/demo/app
```

`stage.sh` prints a prompt to paste into the agent. Record the window, save the video as `static/demo.mp4`, then drag it into a GitHub issue or pull request comment box and put the `https://github.com/user-attachments/assets/...` URL it gives in the README. GitHub does not play a video from the repository in a README, and an upload is limited to 10 MB.

`docs/demo/record.py` records an nvim-only tour without an agent: it drives the tour with `seatmate-nv`, captures the pane with `tmux capture-pane -e` and renders the frames to `docs/images/demo.gif` and `docs/images/tour.png` (needs gopls, rsvg-convert and ffmpeg). The README does not use them.
