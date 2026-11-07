# seatmate

![seatmate](./static/logo.png)

Your seatmate for reading code.

Ask your coding agent to walk you through some code, and it drives the editor next to it the way a colleague would at your desk: it opens files with your picker, jumps with your `gd`, marks the lines it is talking about, and explains each step in chat.

![seatmate walking through a signup flow in Neovim](./docs/images/demo.gif)

## Contents
- [What it does](#what-it-does)
- [Works with](#works-with)
- [Quick start](#quick-start)
- [Customizing](#customizing)
- [More](#more)

## What it does
- Moves with your own keys. It reads your keymaps once (picker, go-to-definition, references, hover) and uses them, so you see the same screens you would see yourself
- Shows where you are. A small route map in the corner lists the steps, marks the current one and what it calls; the lines under discussion get a bracket in the sign column and a short note
- Goes one step at a time and waits for you, so you can ask questions along the way. Good for reading unfamiliar code and for reviewing a change, whether a colleague's PR or what your agent just wrote

## Works with
seatmate is an [Agent Skill](https://agentskills.io) (`SKILL.md`), so it is meant for any coding agent that supports skills, and for any editor. The editor and terminal multiplexer parts live in their own files so more can be added.

- Agents: Claude Code (tested). Codex CLI, GitHub Copilot CLI, Gemini CLI and Cursor read the same skill format; they should work but are not tested yet
- Editors: Neovim 0.10 or later. Others are not supported yet
- Terminal multiplexer: tmux, with the agent and the editor in two panes of the same window
- OS: macOS and Linux

## Quick start
1. Install for Claude Code:

   ```sh
   claude plugin marketplace add kyu08/seatmate
   claude plugin install seatmate@seatmate
   ```

   Other agents and manual installs: see [INSTALL.md](INSTALL.md)
2. If your agent runs commands in a sandbox, allow `seatmate-nv`. For Claude Code, in `~/.claude/settings.json`:

   ```json
   { "sandbox": { "excludedCommands": ["seatmate-nv", "seatmate-nv *"] } }
   ```

3. Open Neovim in a tmux pane next to your agent and ask, in your own words:
   - "Walk me through how signup reaches the database in nvim"
   - "Review the changes on this branch with me in the editor"

The agent posts the route first, then shows one step at a time. Say "next" to move on.

## Customizing
Nothing needs configuring. To adjust it, write `~/.config/seatmate/instructions.md`:

```markdown
key_delay: 0.25
find_file: <leader>ff

Keep each step to a single function.
```

- `key_delay` / `type_delay`: seconds between keys and between typed characters
- `find_file: <leader>ff` and similar lines override the keys seatmate detected
- Anything else is read by the agent as guidance

## More
- [INSTALL.md](INSTALL.md): installing for each agent, sandbox settings
- [CONTRIBUTING.md](CONTRIBUTING.md): tests, repository layout, recording the demo
- License: [MIT](LICENSE)
