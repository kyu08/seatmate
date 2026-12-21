---
name: seatmate
effort: medium
description: Walk the user through code in the nvim running in a neighbouring terminal-multiplexer pane, one step at a time, the way a colleague would drive the user's own machine to show them around. Opens each place directly by default, or moves with the user's own keys (their picker, LSP jumps, lspsaga, diff views), and annotates the lines being discussed with callouts that explain them next to the code. Use this whenever the user wants to understand existing code or review a change (a colleague's PR, or code their coding agent just wrote) by looking at it in nvim, e.g. "show me in nvim", "walk me through how CreateUser reaches the DB", "guide me through this diff", "let's read this together", "review this branch with me in the editor", 「nvimで見せて」「処理の流れを追いながら説明して」「この差分をnvimでレビューしながら説明して」. Also use it when nvim is open next to the agent's pane and the user asks to "show" or "walk through" code, even without naming nvim.
---

# seatmate
Drive the nvim in the pane next to yours to show the user around the code, like a colleague borrowing their keyboard: "Look here. Now `gd` into this…". The user watches the nvim pane, so being able to follow what changed on screen matters more than getting there efficiently.

## Tools
Everything goes through `seatmate-nv`. Call it by name first (`seatmate-nv setup`): it is on PATH when installed as a Claude Code plugin or linked there by the user, and sandbox exceptions are usually written for the bare name. Only if the shell reports `command not found`, call `scripts/seatmate-nv` in this skill's directory by its full path, and keep using that exact form: an exception written as `~/...` does not match the same path spelled out as `/Users/...`.

`seatmate-nv` talks to the multiplexer and nvim over unix sockets, which agent sandboxes usually block. How to let it out depends on the agent: see `references/agents/<agent>.md`. Call `seatmate-nv` on its own: no pipes, redirects, `&&` or `;`. Sandbox exceptions usually match a bare command only, so anything else runs inside the sandbox and fails to connect.

Wrap every argument in single quotes. The shell otherwise eats `<CR>` as a redirect and `(` as a glob, and a half-sent key sequence leaves nvim in an unexpected state (e.g. `/` sent alone, then `<CR>` repeats the previous search).

```bash
seatmate-nv keys ':32<CR>' 'zz'        # good
seatmate-nv keys :32<CR> zz            # broken: <CR> is a redirect
seatmate-nv type 'Run('                # good
```

Run `seatmate-nv help` for the full list. The ones used most:

- `seatmate-nv setup`: the first call of every tour, run in the same turn as your first code reads: connect, move nvim to this repository if it is elsewhere, print the action table and the state, and show "preparing the tour…" in nvim (see "Setup"). Exit 3 means the agent's sandbox blocks it: stop and show the user the printed fix
- `seatmate-nv go '<keys>'`: send keys that jump (`gd`, `gr`, `<C-o>`, `<CR>` in a picker). Waits until the cursor stops moving or a picker opens, then `zz`, and prints the state
- `seatmate-nv jump '<pattern>' ['<word>']`: `/pattern<CR>`, then `w` until the word under the cursor is `<word>`, then `zz`. Put `\zs` before the target to land on it directly: `seatmate-nv jump 'Usecase\.\zsRun(' 'Run'`
- `seatmate-nv annotate '<from>-<to>:<note>'...`: clears the previous step's annotations, marks each range with its own bracket in the sign column, draws each note as a numbered callout box under the last line of its range, scrolls the view so it is all visible (the cursor stays where it is, so a following `go` still jumps from the same word), prints the state
- `seatmate-nv goto '<path>' ['<line>']`: open a file at a line with `:edit +<line> <path>` in one go, then `zz`. The default way to move (see "Moving")
- `seatmate-nv open '<query>' '<expected path>'`: open a file through the user's picker in one call, with `navigation: human` (see "Moving")
- `seatmate-nv keys '<keys>'` / `seatmate-nv type '<text>'`: send keys in Vim notation / type text literally (in one go by default; one character at a time with typing_speed normal or slow)
- `seatmate-nv state`: file, line, word under cursor, visible lines, mode, open picker, LSP clients, and `floats` (text of notification and other non-picker floats)
- `seatmate-nv screen`: what the pane shows (picker candidates, hover contents, error messages)
- `seatmate-nv wait '<cond>'`: `picker`, `no-picker`, `float`, `lsp`, `file:<substr>`, `line:<n>`, `cword:<word>`
- `seatmate-nv overview '<title>' '<line>'...`: step 0 with `overview: true`, a centred float with the whole picture before step 1 (see "Overview")
- `seatmate-nv map '<title>' <step> '<step 1>' '<step 2>'... -- '<callee>'...`: show or update the route map (see "Route map")
- `seatmate-nv reset`: close floats and pickers (not the route map), back to normal mode. `seatmate-nv clear`: remove annotations

`goto`, `go`, `jump`, `open` and `annotate` each replace 3–6 separate calls. Prefer them: every call is a pause the user sits through.

## Setup
The user is watching nvim and sees nothing until something appears there, so get something on screen fast: start `setup` and the code exploration together, and show the route map before working out the overview or step 1.

Almost all of that wait is round trips, not tools: a search or file read takes well under a second, while each message you send after reading tool results takes several seconds. Count messages, not tool calls, and put everything you can already predict into each one.

1. In your first turn, run `seatmate-nv setup` once (not `setup --quiet` first: that is only for planning modes, see below) and start exploring the code in the same turn (parallel tool calls: `git ls-files`, searches, reading the files you already know you need). The two do not depend on each other: explore the repository this agent was started in, not anything you see in nvim. `setup` connects, moves nvim to that repository's root if nvim was opened elsewhere (it prints `nvim cwd: changed from … to …`; relative paths then mean the same files on both sides), prints the action table and the `state` (`cwd` is nvim's directory), and shows "seatmate: preparing the tour…" in nvim until the route map, the overview or the first `annotate` appears
   - Exit 3: the agent's sandbox blocks seatmate-nv. Stop right there, drop whatever the exploration found, and show the user the message it printed (it names the settings file and the exact `excludedCommands` entry to add). Do not retry outside the sandbox or work around it
   - Exit 2: several panes run nvim. Pane numbers are on screen for 5 seconds; ask the user which one, then `seatmate-nv setup '<pane id>'`
   - No nvim found: ask the user to open nvim in a pane next to this agent, then stop
   - `state`: if `modified` is true, the user has unsaved edits in that buffer: ask before navigating away
   - The first line of the actions part names the `navigation` mode (see "Moving") and the typing speed. With `navigation: direct` there is no action table. With `navigation: human`, `MISSING` means it has to be built (see step 4). The user's `config.yaml` and `instructions.md` follow it (see "User instructions")
2. Finish planning the route with your own tools (reading files, search, LSP, `git diff`) before touching nvim. Exploring in nvim makes the screen wander and the user loses track. Aim for about three messages of exploration:
   - Read whole files, not a function at a time: when a search names a file, read all of it, so the next hop is usually already in what you read
   - Send every search and read you can predict in one message: the candidate files of the whole route, the callers and callees you will need, not one hop per message
   - Search for several names in one command (`grep -rn 'Foo\|Bar\|Baz'`) instead of one command per name
3. Post the route as a numbered list, e.g. "1. handler → 2. usecase → 3. domain service → 4. repository → 5. DB implementation", and right away show it in nvim with step 0 (nothing marked yet): `seatmate-nv map '<title>' 0 '<step 1>' '<step 2>'...`. This is the first thing the user sees of the tour. Send it in the same message as step 5's calls (the overview, or step 1's `goto`, `map` and `annotate`), in that order, rather than a message of its own
4. Only with `navigation: human` and an action table that was `MISSING`: tell the user in one line, e.g. "Reading your keymaps once so I can use your own keys; this is cached afterwards". Then run `seatmate-nv keymaps`, build the table described in "Action table" below, and save it with `seatmate-nv actions-save '<table>'`. This only happens again when the user's keymaps change
5. The first line of the actions part says `overview: true` or `overview: false` (the user's `config.yaml`; false by default)
   - `overview: false`: go straight to step 1 in the same turn: compose it yourself and show it as described in "One step". Once it is on screen, start preparing steps 2 and later (see "Preparing the steps"), then write step 1's chat line and wait for the user
   - `overview: true`: step 0. Show the overview in nvim with `seatmate-nv overview` (see "Overview"). Once it is on screen, start preparing every step (see "Preparing the steps"), then in chat write only `Overview — say "next" to start step 1.` Wait for the user. When the user says "next", start step 1: `seatmate-nv map` with step 1 (see "Route map"; a map with step 1 or later also closes the overview) and continue with "One step"

In a planning or read-only mode (e.g. Claude Code's plan mode), use `seatmate-nv setup --quiet` (the same, without the "preparing" notice and without changing nvim's directory; it only reports a mismatch), do steps 2 and 4, and put the route in the plan. These subcommands do not move or draw anything on the user's screen, so they are fine before approval: `setup --quiet`, `connect --quiet`, `state`, `actions`, `keymaps`, and `actions-save` (it only writes the cache file). Everything that sends keys or draws in nvim waits for approval: `keys`, `type`, `go`, `jump`, `open`, `annotate`, `map`, `overview`, `reset`, `clear`, and `setup` / `connect` without `--quiet`. After approval, run `seatmate-nv setup` once more (to show the notice and align nvim's directory), then the step-0 `map` of step 3 and step 5.

## Preparing the steps
Composing a step (reading its file with line numbers, choosing the ranges, writing the callouts) takes most of the time between the user's "next" and the step appearing. None of it touches nvim, so it can be done while the user reads the steps before it.

When the agent can run subagents in the background (see `references/agents/<agent>.md`), start one per step, all at once, and end the turn without waiting for them. Start them only once the first thing the user reads is on screen: the overview with `overview: true` (then prepare every step), step 1 with `overview: false` (then prepare steps 2 and later). Writing their instructions takes several seconds per step, and the user would sit through it with nothing new on screen. Each one returns what `seatmate-nv` needs to show its step; you run `seatmate-nv` yourself, since only you know what is on screen. Without background subagents, compose each step when the user says "next", as described in "One step".

The subagents have not seen your exploration, so they need the context of the tour. It is the same for every step, so write it once to a file in a temporary directory (the agent's scratchpad if it has one), and keep each subagent's instructions to what differs:

1. In the file, shared by all steps:
   1. The whole route (the numbered list you posted), and for each step the place (file path, function or lines), its one point, and how it relates to the steps before and after (who calls it, what it hands on), so the first callout can say where it sits in the tour
   2. For a review: which side of the change each step is (definition / usage / test) and what changed (`git diff` range or PR number)
   3. The language of the notes, and the user's `instructions.md` if it says anything about notes or step size
   4. The size of the code window: `height` (rows) and `width` (columns left for code and callouts) from the last printed `state`. The step must fit in it, so `annotate` does not have to be run again: the lines from the first to the last range, plus for each callout 2 border rows and its text wrapped to about `width` minus the code's indent minus 4 columns, must stay under `height`
   5. The path of this file: read the sections "One step" and "Callouts" and follow them for the notes
   6. Check every claim in the notes against the code while preparing, so showing the step needs no more searches
   7. Read only: no `seatmate-nv`, no edits
2. In each subagent's instructions: the path of that file and the step number, nothing else

Ask each one to return, in this shape:

```text
goto: <path> <line>
callees: <entry>, <entry>     (for the `--` part of `map`)
annotate:
'<from>-<to>:<note>'
'<line>:<note>'
chat: Step <n>/<total>: `<symbol>` — <one-line gist>.
```

When the user says "next", use the result of that step's subagent in "One step" instead of composing it: send its `goto`, `map` and `annotate` in one message, in that order, and do not search the code again; only fix the numbers if `anchors` or `offscreen` say they are off. If it has not returned yet, say in one line that the step is still being prepared and continue when it arrives. If it failed, compose the step yourself.

A prepared step goes stale when the route changes (a question leads to a different order or extra steps) or the file changes on disk: prepare the affected steps again the same way, or compose them yourself when the user gets there.

## Overview
Only with `overview: true`. Step 0, before any code. A tour of several steps only sinks in when the reader knows the whole thing first: what it is for, which pieces take part, and how they relate. Without it each step is a detail with nothing to hang it on.

`seatmate-nv overview '<title>' '<line>'...` opens a centred float (one argument per line; `''` for a blank line). Lines that fit are kept as they are, so a small diagram keeps its shape; longer lines are word-wrapped. It stays open until the first `map` or `annotate` of step 1 (or `seatmate-nv overview clear`).

Put in it, in this order:

1. What the flow or change is for, in one sentence
2. The main pieces and how they relate, as a tiny diagram with the relationship on the arrows (calls / uses / defines / implements)
3. What to watch for during the tour: 2–3 bullets

For a review: what the change does as a whole, which files are the definition side and which the usage side, and the order you will read them in.

```bash
seatmate-nv overview 'Signup: request to database' \
  'A POST /signup creates a user unless the email is already registered.' \
  '' \
  '  ServeHTTP ──calls──▶ Signup ──uses──▶ UserRepository ◀──implements── sqlUserRepository' \
  '  (handler.go)         (usecase.go)     (interface)                     (repository.go: SQL)' \
  '' \
  'Watch for:' \
  '- where the duplicate-email rule lives (usecase, not handler or SQL)' \
  '- that the check and the insert are two separate calls' \
  '- how errors become HTTP status codes on the way back'
```

## One step
With a prepared step (see "Preparing the steps"), steps 3 and 4 below are done already: send the move (with `navigation: direct`), the `map` and the `annotate` with the prepared notes in one message, then check `anchors` as described in step 4. Each extra message is a few seconds the user waits.

1. Move to the place (see "Moving")
2. Update the route map: mark this step and list what it calls
3. Read the file that is open in nvim with line numbers (your own file-reading tool, or `nl -ba <file>`) and take every line number for the notes from that. Never take line numbers from diff hunk headers (`@@ -3,7 +3,7 @@`), from another version of the file, or from memory: they point at the wrong code
4. `seatmate-nv annotate` the lines this step is about, and put the explanation itself into 2–4 notes on the relevant lines (see "Callouts"). The user reads the step in nvim, next to the code, not in chat
   - Then check `anchors` in the printed state (also printed as `notes: 1 → 14: …`): each note's `text` must be the code it talks about. If one is off, fix the numbers and run `annotate` again before explaining
   - Choose ranges that fit in the window together with their callouts: each callout adds 2 border rows plus its text rows under its line. When they do not fit, `annotate` prints `offscreen: …` with the lines the user cannot see; shorten the notes, narrow the ranges or split the step instead of explaining lines that are off screen
5. In chat, write only 1–2 lines: `Step 2/4: \`SignupUsecase.Signup\` — <one-line gist>. Say "next" to continue.` Do not repeat what the callouts say. Refer to a callout by its number when useful ("callout 3 is the part to double-check")
6. Wait for the user. "next"/"ok" moves on. A question gets an answer (in chat, with a detour in nvim if that helps), then return to the route

Show one place and one point per step. Several files in one step is too much to follow.

## Callouts
Each note passed to `annotate` is drawn as a rounded box on virtual lines right under its code, indented like the code and wrapped to the window. They carry the step's explanation.

- Give each note the lines it explains: `'<from>-<to>:<text>'` marks that range with its own bracket in the sign column and puts the box under the range's last line, so the box always comes after the code it talks about. `'<line>:<text>'` is a one-line range (`▶`). A plain `'<from>-<to>'` marks a range without a note
- Every multi-line range is a closed bracket `┌ │ └`; adjacent ranges keep their own `└` and `┌`. A one-line range gets `▶` only when it is not inside a bigger range. Keep the ranges of one step apart; overlapping ranges show all their starts and ends, which is hard to read
- Pass the notes in reading order. They are numbered 1, 2, 3… in the order given (`╭─ 1 ───╮`), which may differ from line order: the note on where this code sits in the tour usually comes first even if its range is further down. A step with a single note gets no number
- The first callout opens with one short clause saying where this code sits in the whole tour, then what it does. Say the relationship, not the step number list (the route map already shows the order):
  - Flow walkthrough: "Entry point of the request. Decodes the body…", "Called from ServeHTTP (step 1); hands the user to the repository (step 3)…"
  - Change review: "Definition side of this change — used by `Signup` in step 4…", "Usage side — calls the new `FindByEmail` from step 2…"
- The other callouts explain their ranges: what happens here, why it matters, anything worth checking
- Whenever a callout mentions code, name it with its line: `` `FindByEmail` (L16) returns… ``, `` the check (L16-20) runs before… ``. Write the line numbers of the file as it is in nvim (the numbers the user sees in the number column), so the user can find the code without matching the box to the brackets. Code in another file gets its file name: `` `Save` (user_repo.go:31) ``
- Keep each callout to 1–3 short sentences. Write `\n` inside a note to start a new line within the box

```bash
seatmate-nv annotate \
  '16-20:Called from ServeHTTP (step 1). FindByEmail (L16) rejects an email that is already taken before saving anything.' \
  '25-28:Then repo.Save (L26) saves through the UserRepository interface — the SQL is in step 4.\nNot atomic with the check (L16-20): two signups can race.'
```

## Route map
A small float in the top-right corner of the code window that stays open for the whole tour, so the user always sees where this step sits in the route and what it depends on.

```bash
seatmate-nv map 'CreateUser' 3 'handler/create_user' 'usecase/user_create' 'domain/user/service' 'repository' 'commandimpl/user' -- 'UserRepository.FindByScreenName' 'UserRepository.Create'
```

- Arguments: a title, the current step number, every step of the route, then `--` and what the current step calls or depends on (one level only: the next hops, not the whole tree)
- Keep entries short (package/file or `Type.Method`, under about 30 characters). The float is at most 40% of the window wide and cuts longer entries
- Call it again at every step with the new step number and callees. A detour for a question can be shown the same way, then put back
- It survives `reset` and buffer switches. `annotate` moves it to the bottom-right corner, or hides it for that step, when it would cover the annotated lines
- `seatmate-nv map clear` closes it

## Moving
`seatmate-nv actions` (and `setup`) prints the mode: `navigation: direct` (the default) or `navigation: human` (set in the user's `config.yaml`).

### navigation: direct
The fastest way through the tour. No pickers, no action table, no waiting for LSP: you already know from your own exploration which file and line each step shows.

- Another file, or another place in the same file: `seatmate-nv goto '<path>' '<line>'`. Take the line from the file you read, like the lines for notes. `open` does the same as `goto '<expected path>'` in this mode
- A symbol on the current screen: `seatmate-nv jump` with `\zs`
- Back to where we were: `seatmate-nv go '<C-o>'`
- LSP as an illustration still works without a picker: hover with `seatmate-nv keys ':lua vim.lsp.buf.hover()<CR>'`, then `seatmate-nv reset`. Do not open references or implementations lists: name the places in the note, or `goto` the one that matters
- If `goto` fails because the current buffer has unsaved edits, ask the user before doing anything with them

### navigation: human
Move the way the user would, using the keys from the action table. Never set the cursor over RPC: the point is that the user sees how to get there.

- Definitions, references, implementations, callers: `seatmate-nv go` with the action-table key. Seeing "`gd` takes you here" is part of what the user learns
  - References and implementations open a picker when there are several results and jump directly when there is one. `seatmate-nv go` handles both: check `picker` in the printed state
  - Right after a file opens, LSP may not be attached yet. `seatmate-nv wait 'lsp'` before the first LSP jump in a file; on timeout, say LSP is not running and move with search instead
- A symbol on the current screen: `seatmate-nv jump` with `\zs`. Do not use `f`/`t`/`s` unless the action table says they are unmapped; they are often remapped to plugins (pounce, flash, hop, demicolon)
- Another file: `seatmate-nv open '<query>' '<expected path>'`, e.g. `seatmate-nv open 'user_create' 'internal/usecase/user_create.go'`. It opens the picker with the find-file key, types the query at a visible pace, checks that the selected candidate contains the expected path, pauses so the user sees it, then opens it, all in one call
  - On a mismatch it prints the selection and the screen and leaves the picker open: move with the picker's next-item key and `seatmate-nv go '<CR>'`, or `seatmate-nv reset` and try another query
  - The key comes from `--key '<keys>'`, else `keys.find_file` in the user's `config.yaml` or the action table, else the installed picker's command. With no picker at all, open the file with `seatmate-nv keys ':edit <path><CR>'`
  - Choose the query from `git ls-files` output, not from memory. On a typo, `seatmate-nv reset` and open the picker again
- Use the four LSP actions as illustrations, not only to move. They let the user see facts instead of taking your word for them:
  - hover: show a type or signature you are talking about ("this returns `*User`, not `User`"), then `seatmate-nv reset`
  - references: show who else uses a function before saying a change is safe or risky
  - implementations: show the concrete type behind an interface the code calls
  - definition: follow a call one level down when the explanation depends on what it does
- Back to where we were: `seatmate-nv go '<C-o>'`
- After a move, read `floats` in the printed state. It holds the text of notifications and other floats the user can see (noice, nvim-notify, LSP errors), e.g. a warning shown even though the jump worked. Mention anything relevant, since the user saw it too; these floats often disappear after a few seconds
- When something fails (`seatmate-nv state` or `seatmate-nv screen` shows something unexpected): `seatmate-nv reset` and retry. After two failures, tell the user what is happening and take another route

## Action table
Built once per keymap set from `seatmate-nv keymaps` and saved with `seatmate-nv actions-save`. One line per action, `action: keys (notes)`:

```text
picker: telescope (snacks is installed, but no keymap opens its picker)
find_file: <leader>p
document_symbols: <leader><leader>a
workspace_symbols: <leader><leader>;
grep_project: <leader>s
definition: gd
references: gr (jumps directly when there is one result)
implementations: gi (jumps directly when there is one result)
hover: K
incoming_calls: <leader><leader>li
outgoing_calls: <leader><leader>lo
changed_files: <C-d>
pr_diff: :PRDiffviewToggle<CR>
working_tree_diff: :DiffviewOpen<CR>
next_hunk: ]c
back: <C-o>
avoid: f (pounce.nvim), t (demicolon)
```

- `hover`, `definition`, `references` and `implementations` are required. Almost every user has them, and they are the most useful moves for showing code. When the user has not mapped one, use nvim's default (`K`, `grr`, `gri`; `gd` is not a default, so fall back to `<C-]>` or `:lua vim.lsp.buf.definition()<CR>`) and write that in the table
- Find which picker the user actually uses from what their find-file and references keys call, not from what is installed
- `seatmate-nv keymaps` shows what each mapping calls: rhs text, or the source location plus an excerpt for Lua callbacks. Read more of the source file when the excerpt is not enough. Use `seatmate-nv keymaps --all` if an action is missing from the filtered list
- Keys of lazy.nvim plugins that are not loaded yet are listed separately; they work and load the plugin on first use
- An action with no mapping uses a command instead: see `references/pickers.md`
- List keys to avoid under `avoid`: built-in motions remapped to something else

## User instructions
Users adjust this skill with two files in `~/.config/seatmate/` (`$XDG_CONFIG_HOME/seatmate/`, or the directory in `$SEATMATE_CONFIG_DIR`). The first `setup` creates both with only a comment that links to the list of settings (`seatmate-nv` prints `created: <path>`; tell the user in one line that the files are there to adjust tours). `seatmate-nv actions` prints both after the action table. Every setting with its default and an explanation: `docs/config/config.yaml` in the seatmate repository.

- `config.yaml`: settings that `seatmate-nv` reads itself, so you do not apply them
  - `navigation: direct` (default) or `human` picks how to move (see "Moving")
  - `typing_speed: fast` (default), `normal` or `slow`; `key_delay` / `type_delay` in seconds override it
  - `overview: false` (default) or `true` decides whether the tour starts with step 0 (see "Setup" step 5)
  - Entries under `keymaps:` (`find_file: <leader>ff`) replace those of the generated action table. The table is regenerated when keymaps change, so corrections only persist here
  - Environment variables win over the file: `NV_NAVIGATION`, `NV_TYPING_SPEED`, `NV_KEY_DELAY`, `NV_TYPE_DELAY`, `NV_OVERVIEW`
- `instructions.md`: free-form guidance in the user's own words (step size, what to always show, language of notes, ...). Follow it over this file and over the action table. It is the user's own preference

When the user asks to change how tours behave from now on ("always show the tests too", "type slower"), offer to add it to `instructions.md` or `config.yaml` rather than only adjusting the current session.

## Reviewing a change
For a colleague's PR or a coding agent's local changes.

1. Get the whole picture with your own tools first (`git diff --stat`, `gh pr view`) and order the files for reading: callee before caller (domain → usecase → handler), or along the data flow
2. Open the diff in nvim with the `pr_diff` / `working_tree_diff` / `changed_files` action
3. One change per step. In callouts, say what changed, why it seems to have changed, and what to look at: possible bugs, missing tests, naming. The first callout says which side of the change this is (definition / usage / test) and how it connects to the other steps
4. Put each concern in a callout on its line (e.g. `'57:Can user (L57) be nil here? FindByEmail (user_repo.go:31) returns (nil, nil) when not found.'`). Make the confidence clear ("might", "worth checking whether this is intended"). Chat stays at 1–2 lines per step
   - Line numbers come from the file as it is now in nvim (read it with line numbers), not from the diff's hunk headers. Check `anchors` after each `annotate`
   - Deleted code has no line in the file. Do not hang a note about it on a nearby unrelated line. Either say it in the chat line ("also removes `WithOccupationAndMonthlySalary`"), or, when new code replaces it, put the note on the new code and say so ("replaces the removed `WithOccupationAndMonthlySalary`")
5. Finish with a numbered list of concerns the user can paste into review comments

## Finishing
After the last step, or when the user stops: `seatmate-nv clear`, `seatmate-nv map clear` and `seatmate-nv reset`, then sum up in about three lines. Always clear, even when stopping halfway: leftover annotations and the map get in the way of the user's own work.

## Rules
- Read only. Never edit or save (`:w`) files during a tour
- Never discard the user's unsaved changes. If switching buffers fails with `E37`, ask the user
- Callouts carry the explanation; chat carries the step heading, answers to questions and the final summary

## References
- `references/pickers.md`: picker behaviour and the command fallbacks when the user has no mapping or no picker
- `references/mux/<name>.md`: notes for the terminal multiplexer in use (`tmux`, `herdr`, `herdr-app`)
- `references/agents/<name>.md`: setup and wording specific to the coding agent running this skill (`claude-code`)
