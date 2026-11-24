# Install
seatmate is a standard Agent Skill: the `skills/seatmate/` directory. Install it the way your agent installs skills, then let `seatmate-nv` run outside the agent's sandbox if it has one. `seatmate-nv` needs to reach the terminal multiplexer's socket (tmux, herdr or herdr-core) and Neovim's RPC socket, which sandboxes block by default.

## Contents
- [Claude Code](#claude-code)
- [Other agents](#other-agents)
- [Check the setup](#check-the-setup)

## Claude Code
### As a plugin
```sh
claude plugin marketplace add kyu08/seatmate
claude plugin install seatmate@seatmate
```

The plugin puts `seatmate-nv` on the Bash tool's PATH. With the sandbox on, add it to `sandbox.excludedCommands` in `~/.claude/settings.json`:

```json
{
  "sandbox": {
    "excludedCommands": ["seatmate-nv", "seatmate-nv *"]
  }
}
```

### By hand
Link the skill into your skills directory, and `seatmate-nv` into a directory on your PATH:

```sh
git clone https://github.com/kyu08/seatmate ~/code/seatmate
ln -s ~/code/seatmate/skills/seatmate ~/.claude/skills/seatmate
ln -s ~/code/seatmate/bin/seatmate-nv ~/.local/bin/seatmate-nv
```

The skill calls `seatmate-nv` by name, so the sandbox exception is the same as for the plugin:

```json
{
  "sandbox": {
    "excludedCommands": ["seatmate-nv", "seatmate-nv *"]
  }
}
```

If you set `CLAUDE_CONFIG_DIR`, link the skill into that directory instead of `~/.claude`.

Without the PATH link, the skill falls back to calling `scripts/seatmate-nv` by its full path. Exceptions match the command text literally, so write the path exactly as it is called: the agent usually spells it out (`/Users/you/.claude/skills/...`), which an entry written with `~` does not match.

## Other agents
Codex CLI, Gemini CLI, Cursor and GitHub Copilot read Agent Skills from `~/.agents/skills`. Copying or linking `skills/seatmate` there should make the skill available:

```sh
ln -s ~/code/seatmate/skills/seatmate ~/.agents/skills/seatmate
```

These agents have not been tested yet, and each sandbox needs its own exception for `seatmate-nv`. Reports and pull requests with working settings are welcome.

## Check the setup
1. Open Neovim in a tmux or herdr pane next to your agent
2. Ask the agent: "Show me this file in nvim"
3. The agent runs `seatmate-nv setup`. If it exits with code 3 ("blocked by the agent's sandbox"), the sandbox exception is missing or does not match the way the command was called; the message shows the exact entry to add
