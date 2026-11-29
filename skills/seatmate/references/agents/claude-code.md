# Claude Code
Setup and wording specific to running seatmate in Claude Code.

## Sandbox
When the Bash sandbox is on, `seatmate-nv` cannot reach the multiplexer socket (tmux, herdr or herdr-core) or nvim's RPC socket (`Operation not permitted`). Add it to `sandbox.excludedCommands` in `~/.claude/settings.json` (or `$CLAUDE_CONFIG_DIR/settings.json`), once without and once with arguments. Exceptions match the command text, so write it the way the skill calls it.

Installed as a plugin (`seatmate-nv` is on PATH through the plugin's `bin/`):

```json
{
  "sandbox": {
    "excludedCommands": ["seatmate-nv", "seatmate-nv *"]
  }
}
```

Installed by linking the skill directory: link `bin/seatmate-nv` into a directory on PATH as well, and use the same bare-name exception.

- When `seatmate-nv` is not on PATH and the skill falls back to the full path, the exception must match the exact text of the call. Claude Code spells the path out (`/Users/<name>/.claude/skills/seatmate/scripts/seatmate-nv`), and an entry written with `~` does not match it: the call then runs inside the sandbox and fails with `Operation not permitted`
- Do not use the plugin's install path in an exception: it lives under a versioned cache directory and changes on every update
- Exceptions match a bare command only. `seatmate-nv ... | head`, `seatmate-nv ... && seatmate-nv ...` or `VAR=x seatmate-nv ...` run inside the sandbox and fail to connect
- Without the sandbox, nothing is needed
- When the exception is missing, `seatmate-nv setup` exits with code 3 and prints the settings file and the exact entry to add. Show that to the user and stop; do not retry with the sandbox disabled (auto mode refuses it anyway, and it would bypass the user's setting)

## Tools and modes
- `effort: medium` in the skill's frontmatter applies from the moment the skill starts to the end of that turn: exploring, planning the route and showing the first thing. That turn is a chain of round trips the user waits through, and medium shortens each one without making the route or the callouts sloppy. Later turns ("next") use the session's effort. `CLAUDE_CODE_EFFORT_LEVEL` wins over it
- Plan mode: run the subcommands that do not touch the screen (`setup --quiet`, `state`, `actions`, `keymaps`, `actions-save`) while planning, so the plan starts from the real file and position with the action table ready. Write the route in the plan. Sending keys, `go`, `jump`, `open`, `annotate`, `map`, `overview` and `setup` without `--quiet` (it shows the "preparing" notice) wait until the plan is approved
- Reading files and searching: use Read and Grep to plan the route before touching nvim
- Preparing the steps: after the call that shows the first thing the user reads has returned (`seatmate-nv overview`, or step 1's `annotate` with `overview: false`), write the shared file to the scratchpad directory with Write, then start the subagents with the Agent tool, one call per step, all in one message, with `run_in_background: true`, `effort: "medium"` and the default (general-purpose) agent type. Each prompt is only the file path and the step number (e.g. `Read /…/scratchpad/tour.md and prepare step 3.`)
- Each result comes back as a notification that starts a new turn while the user may still be reading. In that turn write only one line such as `Step 3 is ready.` (Claude Code asks again when a turn has no visible output) and do not run `seatmate-nv`, so the screen does not change under the user. When the user says "next" before the step's result arrives, say in one line that it is still being prepared; the notification then starts the turn in which you show it. In plan mode, start them after the plan is approved
- Output from `seatmate-nv keymaps --all` can exceed the tool output limit; Claude Code then saves it to a file and shows a preview. Read that file in parts
