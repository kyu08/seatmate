# Pickers and command fallbacks
Read this when the action table has no key for an action, or the user has no picker.

## Detecting an open picker
`seatmate-nv state` reports `picker` and `seatmate-nv wait 'picker'` waits for one. Detection uses the filetype of the picker's buffer:

- telescope: `TelescopePrompt`, `TelescopeResults`
- snacks.picker: `snacks_picker_input`, `snacks_picker_list`
- fzf-lua: `fzf` (a terminal buffer: typed text goes to fzf, not to an nvim buffer)
- mini.pick: `minipick`
- no picker: `quickfix` when the quickfix window has focus, `cmdline-completion` while the command-line completion menu is shown

For a picker not in this list, use `seatmate-nv wait 'float'` and `seatmate-nv screen`.

## Inside a picker
- Type the query with `seatmate-nv type`, then check the candidates with `seatmate-nv screen` before choosing
- Next/previous candidate: `<C-n>`/`<C-p>` in telescope, snacks.picker, fzf-lua and mini.pick by default. The user may have remapped them: check `seatmate-nv keymaps --all` or the picker's config if the cursor does not move
- Choose with `seatmate-nv go '<CR>'`, close with `seatmate-nv reset`
- For files, `seatmate-nv open '<query>' '<expected path>'` does all of this in one call. It reads the selected candidate from telescope and snacks.picker through their APIs, and from the line marked `▌`/`>`/`❯` in other pickers (fzf-lua)
- To fix a typo, `seatmate-nv reset` and open the picker again. Clearing the prompt with keys is unreliable: `<C-u>` is often remapped (telescope uses it for preview scrolling in some configs), and fzf-lua's prompt is a terminal

## Commands when there is no mapping
Type these with `seatmate-nv keys` so the user sees them. Pick the column of the picker the user uses.

- find_file: telescope `:Telescope git_files<CR>` / fzf-lua `:FzfLua git_files<CR>` / snacks `:lua Snacks.picker.git_files()<CR>` / mini.pick `:Pick files<CR>` / none `:find <path><Tab>`
- grep_project: `:Telescope live_grep<CR>` / `:FzfLua live_grep<CR>` / `:lua Snacks.picker.grep()<CR>` / `:Pick grep_live<CR>` / none `:vimgrep /pattern/ **/*.go<CR>` then `:copen<CR>`
- document_symbols: `:Telescope lsp_document_symbols<CR>` / `:FzfLua lsp_document_symbols<CR>` / `:lua Snacks.picker.lsp_symbols()<CR>` / none `:lua vim.lsp.buf.document_symbol()<CR>`
- references: `:Telescope lsp_references<CR>` / `:FzfLua lsp_references<CR>` / `:lua Snacks.picker.lsp_references()<CR>` / none `:lua vim.lsp.buf.references()<CR>` (quickfix)
- implementations: same pattern with `lsp_implementations` / `vim.lsp.buf.implementation()`
- incoming_calls / outgoing_calls: `:lua vim.lsp.buf.incoming_calls()<CR>` / `:lua vim.lsp.buf.outgoing_calls()<CR>` (quickfix), or `:Lspsaga incoming_calls<CR>` when lspsaga is installed
- definition: `gd` is `vim.lsp.buf.definition()` in most configs; otherwise `:lua vim.lsp.buf.definition()<CR>`
- hover: `K` is built in since nvim 0.10
- diff: `:DiffviewOpen<CR>` when diffview.nvim is installed; otherwise `:Gitsigns diffthis<CR>`, or step through hunks with `]c`

The fzf-lua, snacks and mini.pick commands are from their documentation and have not been tried. If one fails, check `seatmate-nv screen` for the error and fall back to the "none" column.

## Quickfix (no picker)
- Results land in the quickfix window. Move with `j`/`k` in it and open with `<CR>`, or use `:cnext<CR>`/`:cprev<CR>` from the code window
- `seatmate-nv go '<CR>'` from the quickfix window waits for the jump like any other
- Close it with `:cclose<CR>` before the next step
