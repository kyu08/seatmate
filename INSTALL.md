# Install
seatmate is a standard Agent Skill: the `skills/seatmate/` directory. Install it the way your agent installs skills, then let `seatmate-nv` run outside the agent's sandbox if it has one. `seatmate-nv` needs to reach the tmux server socket and Neovim's RPC socket, which sandboxes block by default.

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
Link or copy the skill into your skills directory:

```sh
git clone https://github.com/kyu08/seatmate ~/code/seatmate
ln -s ~/code/seatmate/skills/seatmate ~/.claude/skills/seatmate
```

The skill then calls the script by its full path, so the sandbox exception uses that path:

```json
{
  "sandbox": {
    "excludedCommands": [
      "~/.claude/skills/seatmate/scripts/seatmate-nv",
      "~/.claude/skills/seatmate/scripts/seatmate-nv *"
    ]
  }
}
```

If you set `CLAUDE_CONFIG_DIR`, use that directory instead of `~/.claude`.

## Other agents
Codex CLI, Gemini CLI, Cursor and GitHub Copilot read Agent Skills from `~/.agents/skills`. Copying or linking `skills/seatmate` there should make the skill available:

```sh
ln -s ~/code/seatmate/skills/seatmate ~/.agents/skills/seatmate
```

These agents have not been tested yet, and each sandbox needs its own exception for `seatmate-nv`. Reports and pull requests with working settings are welcome.

## Check the setup
1. Open Neovim in a tmux pane next to your agent
2. Ask the agent: "Show me this file in nvim"
3. The agent runs `seatmate-nv connect`. If it reports `Operation not permitted`, the sandbox exception does not match the way the command was called
