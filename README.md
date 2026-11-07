# seatmate

![seatmate](./static/logo.png)

Your seatmate for reading code.

seatmate is a skill for AI coding agents. Ask your agent to walk you through some code or a change, and it drives the Neovim in the pane next to it, one step at a time: it opens files with your picker, jumps with your `gd` and `gr`, shows types with your hover, highlights the lines it is talking about, and explains in chat. It feels like a colleague who rolls their chair over and says "Here, let me show you".

It is made for two things:

- Understanding existing code: "Walk me through how a request reaches the database"
- Reviewing changes, whether a colleague's PR or what your coding agent just wrote: "Review this branch with me in the editor"

## Contents
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Install](#install)
- [Usage](#usage)
- [Customizing](#customizing)
- [Development](#development)
- [License](#license)

## How it works
- The agent and Neovim sit in two panes of the same tmux window. seatmate finds the Neovim pane and connects to its RPC socket; nothing has to be configured in Neovim
- It moves with your own keys. On first use it reads your keymaps (including lazy.nvim key specs and Lua callbacks) and works out which key opens files, jumps to definitions, shows references, and so on. The result is cached until your keymaps change
- Keys are typed into the pane at a visible pace, so you see the picker open and narrow down the way it does when you use it yourself. Positions are checked over RPC after each move
- Lines under discussion are marked with a bracket in the sign column (the code itself keeps its colours) and get a short note at the end of the line. Everything is removed when the tour ends
- A small route map in the corner of Neovim lists the steps, marks the current one, and shows what it calls, so you always know where you are
- Each step ends with an explanation in chat, and the agent waits for you before moving on, so you can ask questions along the way
- Pickers: telescope, fzf-lua, snacks.picker and mini.pick are detected. Without any of them, seatmate falls back to built-in commands and the quickfix list

## Requirements
- Neovim 0.10 or later
- tmux
- bash, and `lsof` (optional, for Neovim instances started with `--listen`)
- macOS or Linux
- A coding agent that supports Agent Skills (`SKILL.md`). Tested with Claude Code

## Install
See [INSTALL.md](INSTALL.md). In short, for Claude Code:

```sh
claude plugin marketplace add kyu08/seatmate
claude plugin install seatmate@seatmate
```

If your agent runs commands in a sandbox, allow `seatmate-nv` to run outside it; INSTALL.md has the settings.

## Usage
Open Neovim in a pane next to your agent, then ask in your own words:

- "Show me in nvim how `CreateUser` gets from the handler to the database"
- "Walk me through `internal/usecase` in the editor"
- "Review the changes on this branch with me in nvim"

The agent posts the route first ("1. handler → 2. usecase → 3. repository"), then takes one step at a time. Say "next" to continue, or ask anything at any step.

## Customizing
Everything works without configuration. To adjust seatmate, create `~/.config/seatmate/instructions.md` (or `$XDG_CONFIG_HOME/seatmate/instructions.md`, or the path in `$SEATMATE_CONFIG`):

```markdown
key_delay: 0.25
type_delay: 0.08
find_file: <leader>ff

Keep each step to a single function.
Always show the test for the code we are looking at.
```

- `key_delay` / `type_delay`: seconds between keys and between typed characters
- Lines like `find_file: <leader>ff` override what seatmate detected from your keymaps
- Anything else is read by the agent as guidance

For larger changes (a new terminal multiplexer, another editor, a new picker), see the files under `skills/seatmate/references/` and `skills/seatmate/scripts/mux/`, and send a pull request.

## Development
```sh
tests/setup.sh            # clone picker plugins into .test-plugins/
tests/run.sh none         # or telescope, fzf-lua, snacks
```

`tests/run.sh` starts its own tmux server, opens a fixture file in Neovim with a minimal config, and drives it through `seatmate-nv` the way the skill does. CI runs it for every picker on Neovim 0.10 and stable.

Layout:

- `skills/seatmate/SKILL.md`: what the agent follows
- `skills/seatmate/scripts/seatmate-nv`: the command the agent runs; `guide.lua` runs inside Neovim over RPC
- `skills/seatmate/scripts/mux/`: one file per terminal multiplexer
- `skills/seatmate/references/`: pickers, multiplexers and agent-specific notes, read on demand
- `bin/seatmate-nv`: entry point on PATH for plugin installs
- `.claude-plugin/`: Claude Code plugin and marketplace manifests

## License
[MIT](LICENSE)
