<div align="center">

<img src="./static/logo.png" alt="seatmate" />

An agent skill that drives your editor and walks you through code, like a seatmate.

`seatmate` is an [Agent Skill](https://agentskills.io) that lets your coding agent drive the editor next to it and walk you through code, one step at a time, the way a colleague would at your desk.

[![CI](https://github.com/kyu08/seatmate/actions/workflows/ci.yml/badge.svg)](https://github.com/kyu08/seatmate/actions/workflows/ci.yml)
[![License:MIT](https://img.shields.io/static/v1?label=License&message=MIT&color=blue&style=flat)](https://github.com/kyu08/seatmate/blob/main/LICENSE)
[![Agent Skill](https://img.shields.io/badge/Agent_Skill-SKILL.md-8A2BE2?style=flat)](https://agentskills.io)
[![Neovim >= 0.10](https://img.shields.io/badge/Neovim-%3E%3D0.10-57A143?style=flat&logo=neovim&logoColor=white)](https://neovim.io)
[![tmux](https://img.shields.io/badge/tmux-1BB91F?style=flat&logo=tmux&logoColor=white)](https://github.com/tmux/tmux)

<img src="./docs/images/demo.gif" alt="seatmate walking through a signup flow in Neovim" />

</div>

# 🛠️ Features
- Moves fast. By default it opens each place directly with `:edit`, without pickers. With `navigation: human` it moves the way you would instead: it reads your keymaps once (picker, go-to-definition, references, hover) and uses them, so you see the same screens you would see yourself
- Starts with the big picture, if you want it. With `overview: true` in `config.yaml`, an overview in the editor says what the flow or change is for, how its pieces relate (a small diagram) and what to watch for before the first step. Off by default, so the tour starts at step 1 sooner
- Explains next to the code. Each step's explanation appears in callouts right under the lines it talks about, so you read the code and the explanation together instead of switching to the chat
- Shows where you are. A small route map in the corner lists the steps, marks the current one and what it calls; the lines under discussion get a bracket in the sign column
- Goes one step at a time and waits for you, so you can ask questions along the way. Good for reading unfamiliar code and for reviewing a change, whether a colleague's PR or what your agent just wrote
- Prepares the steps while you read. In Claude Code, subagents write the callouts of the following steps in the background while you read the first one (or the overview), so saying "next" brings up the next step without waiting for the agent to read and explain the code

# 🤝 Works with
seatmate is an Agent Skill (`SKILL.md`), so it is meant for any coding agent that supports skills, and for any editor. The editor and terminal multiplexer parts live in their own files so more can be added.

- Agents: Claude Code (tested). Codex CLI, GitHub Copilot CLI, Gemini CLI and Cursor read the same skill format; they should work but are not tested yet
- Editors: Neovim 0.10 or later. Others are not supported yet
- Terminal multiplexer: tmux or [herdr](https://herdr.dev) (the TUI or the desktop app), with the agent and the editor in two panes of the same window (a tab in herdr)
- OS: macOS and Linux

# 📦 Installation
## Claude Code
```sh
claude plugin marketplace add kyu08/seatmate
claude plugin install seatmate@seatmate
```

If your agent runs commands in a sandbox, allow `seatmate-nv`. For Claude Code, in `~/.claude/settings.json`:

```json
{ "sandbox": { "excludedCommands": ["seatmate-nv", "seatmate-nv *"] } }
```

## Other agents and manual installs
See [INSTALL.md](INSTALL.md).

# 🚀 Usage
Open Neovim in a tmux or herdr pane next to your agent and ask, in your own words:

- "Walk me through how signup reaches the database in nvim"
- "Review the changes on this branch with me in the editor"

The agent posts the route first, then shows one step at a time. Say "next" to move on.

# ⚙️ Customizing
Nothing needs configuring. The first tour creates two files in `~/.config/seatmate/` with only a comment in them:

- `config.yaml`: settings
- `instructions.md`: guidance for the agent in your own words

```yaml
# config.yaml
navigation: human        # direct (default) opens each place with :edit; human moves with your keymaps and picker
typing_speed: normal     # fast (default) | normal | slow
keymaps:
  find_file: <leader>ff  # overrides a keymap seatmate detected (with navigation: human)
```

```markdown
<!-- instructions.md -->
Keep each step to a single function.
```

Every setting with its default and what it does: [docs/config/config.yaml](docs/config/config.yaml). Examples of instructions: [docs/config/instructions.md](docs/config/instructions.md)

# 🧑‍💻 Contributing
Bug reports, feature requests and questions are welcome as [issues](https://github.com/kyu08/seatmate/issues). Pull requests from outside contributors are not accepted. See [CONTRIBUTING.md](CONTRIBUTING.md) for why, and for what to include in a bug report.

# 📄 License
[MIT](LICENSE)
