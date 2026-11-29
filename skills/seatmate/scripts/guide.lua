-- Functions called by `seatmate-nv` over RPC (`luaeval('dofile(...).fn(...)')`).
-- Annotations and highlights only use extmarks in the `seatmate` namespace, so `clear` removes all of them.
local M = {}

local ns = vim.api.nvim_create_namespace("seatmate")

-- Filetype of the input/list buffer each picker opens. Used to tell whether a picker is open.
-- telescope and snacks were checked against their sources. fzf-lua and mini.pick are from their docs and unverified.
local PICKER_FILETYPES = {
	TelescopePrompt = "telescope",
	TelescopeResults = "telescope",
	snacks_picker_input = "snacks",
	snacks_picker_list = "snacks",
	fzf = "fzf-lua",
	minipick = "mini.pick",
}

-- Pickers we know how to detect. `mod` is the Lua module, `lazy` is the plugin name in lazy.nvim.
local KNOWN_PICKERS = {
	{ name = "telescope", mod = "telescope", lazy = { "telescope.nvim" } },
	{ name = "fzf-lua", mod = "fzf-lua", lazy = { "fzf-lua" } },
	{ name = "snacks", mod = "snacks", lazy = { "snacks.nvim" } },
	{ name = "mini.pick", mod = "mini.pick", lazy = { "mini.pick", "mini.nvim" } },
}

-- Words that suggest a keymap is relevant to code reading. Used to shorten the keymap dump.
local KEYWORDS = {
	"telescope",
	"fzf",
	"snacks",
	"pick",
	"lspsaga",
	"lsp",
	"definition",
	"reference",
	"implementation",
	"hover",
	"symbol",
	"grep",
	"file",
	"calls",
	"diagnostic",
	"diffview",
	"gitsigns",
	"hunk",
	"git",
	"hop",
	"flash",
	"leap",
	"jump",
}

local function ensure_hl()
	vim.api.nvim_set_hl(0, "SeatmateNote", { default = true, link = "DiagnosticVirtualTextInfo" })
	-- Border of the callout boxes notes are drawn in
	vim.api.nvim_set_hl(0, "SeatmateCallout", { default = true, link = "DiagnosticInfo" })
	-- The reading-order number in a callout's top border
	vim.api.nvim_set_hl(0, "SeatmateCalloutNumber", { default = true, bold = true, link = "DiagnosticInfo" })
	-- The range is drawn in the sign column and the line numbers, never behind the code: a background colour
	-- makes code hard to read with some colour schemes. Users can override these groups in their config.
	vim.api.nvim_set_hl(0, "SeatmateRange", { default = true, link = "DiagnosticInfo" })
	vim.api.nvim_set_hl(0, "SeatmateRangeNr", { default = true, link = "DiagnosticInfo" })
end

local function is_float(win)
	return vim.api.nvim_win_get_config(win).relative ~= ""
end

-- The route map lives across RPC calls, but this file is dofile()d on every call, so keep its state in a global
local function map_state()
	_G.seatmate_map = _G.seatmate_map or {}
	return _G.seatmate_map
end

-- seatmate's own floats (the route map, the overview and the "preparing" notice). They are part of the tour, not
-- something the user opened, so float/picker detection and `reset` leave them alone.
local function is_map_win(win)
	local st, ov, pr = _G.seatmate_map, _G.seatmate_overview, _G.seatmate_preparing
	return (st ~= nil and st.win == win) or (ov ~= nil and ov.win == win) or (pr ~= nil and pr.win == win)
end

-- "Preparing" notice: a one-line float in the bottom-right corner of the code window, shown by `setup` / `connect`
-- right away, so the screen does not look stuck while the agent reads code and plans the route. It goes away when
-- the tour shows something (route map, overview, annotate), on `clear` / `reset`, or after PREPARING_TIMEOUT_MS in
-- case the agent never gets that far.
local PREPARING_TIMEOUT_MS = 120000

local function preparing_clear()
	local pr = _G.seatmate_preparing
	if pr and pr.win and vim.api.nvim_win_is_valid(pr.win) then
		vim.api.nvim_win_close(pr.win, true)
	end
	_G.seatmate_preparing = nil
end

local function open_picker()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		local name = PICKER_FILETYPES[vim.bo[vim.api.nvim_win_get_buf(win)].filetype]
		if name then
			return name
		end
	end
	local cur = vim.api.nvim_get_current_win()
	if vim.bo[vim.api.nvim_win_get_buf(cur)].filetype == "qf" then
		return "quickfix"
	end
	local mode = vim.api.nvim_get_mode().mode
	if mode == "c" and vim.fn.pumvisible() == 1 then
		return "cmdline-completion"
	end
	return nil
end

-- Floats other than the route map (hover, pickers, notifications)
local function any_float()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if is_float(win) and not is_map_win(win) then
			return true
		end
	end
	return false
end

-- Text of the floats other than pickers and the route map: notifications (noice, nvim-notify, snacks.notifier),
-- hover, LSP errors. The user sees them, so the agent should too: a jump can succeed and still show a warning.
-- While a picker is open its preview and prompt are floats too; those are left to `seatmate-nv screen`.
local function float_texts()
	if open_picker() then
		return {}
	end
	local out = {}
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if is_float(win) and not is_map_win(win) then
			local buf = vim.api.nvim_win_get_buf(win)
			local parts = {}
			for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 20, false)) do
				l = vim.trim(l)
				if l ~= "" then
					table.insert(parts, l)
				end
			end
			local text = table.concat(parts, " / ")
			if text ~= "" then
				if #text > 200 then
					text = text:sub(1, 200) .. "…"
				end
				table.insert(out, { filetype = vim.bo[buf].filetype, text = text })
			end
		end
	end
	return out
end

-- The last non-floating window. Points at the code window even while a picker or hover is open.
local function code_win()
	local cur = vim.api.nvim_get_current_win()
	if not is_float(cur) then
		return cur
	end
	local prev = vim.fn.win_getid(vim.fn.winnr("#"))
	if prev ~= 0 and not is_float(prev) then
		return prev
	end
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if not is_float(win) then
			return win
		end
	end
	return cur
end

local function cword()
	return vim.api.nvim_win_call(code_win(), function()
		return vim.fn.expand("<cword>")
	end)
end

local function visible_range(win)
	return vim.api.nvim_win_call(win, function()
		return { vim.fn.line("w0"), vim.fn.line("w$") }
	end)
end

-- Current directory of the code window (window-local or tab-local directories included)
local function win_cwd(win)
	return vim.api.nvim_win_call(win, function()
		return vim.fn.getcwd()
	end)
end

function M.cwd()
	return win_cwd(code_win())
end

-- Changes nvim's working directory to `path` so relative paths in the tour (file names in callouts, `open`
-- queries, `file` in the state) mean the same files as in the agent's repository. Uses `:cd`, which also replaces
-- a window- or tab-local directory for the code window.
function M.cd(path)
	vim.api.nvim_win_call(code_win(), function()
		vim.cmd.cd(vim.fn.fnameescape(path))
	end)
	return M.cwd()
end

function M.state()
	local win = code_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local cursor = vim.api.nvim_win_get_cursor(win)
	local wins = {}
	for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		local b = vim.api.nvim_win_get_buf(w)
		table.insert(wins, {
			file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":."),
			filetype = vim.bo[b].filetype,
			float = is_float(w),
			current = w == vim.api.nvim_get_current_win(),
		})
	end
	local clients = {}
	for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
		table.insert(clients, c.name)
	end
	return vim.json.encode({
		file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":."),
		cwd = win_cwd(win),
		line = cursor[1],
		col = cursor[2] + 1,
		cword = cword(),
		visible = visible_range(win),
		height = vim.api.nvim_win_get_height(win),
		-- Columns left for code and callouts (no number or sign column), so whoever writes callouts can size them
		width = vim.api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff - 1,
		modified = vim.bo[buf].modified,
		mode = vim.api.nvim_get_mode().mode,
		filetype = vim.bo[buf].filetype,
		picker = open_picker() or vim.NIL,
		float = any_float(),
		floats = (function()
			local t = float_texts()
			return #t > 0 and t or vim.NIL
		end)(),
		map = map_state().items and {
			step = map_state().current,
			corner = map_state().corner or "top",
			hidden = map_state().hidden == true,
		} or vim.NIL,
		-- The notes on screen and the code they are attached to, in reading order. Check after every annotate that
		-- each `text` is the code the note talks about
		anchors = (_G.seatmate_anchors and #_G.seatmate_anchors > 0) and _G.seatmate_anchors or vim.NIL,
		overview = (_G.seatmate_overview ~= nil and vim.api.nvim_win_is_valid(_G.seatmate_overview.win)),
		lsp = clients,
		windows = wins,
	})
end

-- "file:line:col" of the code window. `seatmate-nv` polls this to know when a jump has finished.
function M.pos()
	local win = code_win()
	local cursor = vim.api.nvim_win_get_cursor(win)
	return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)) .. ":" .. cursor[1] .. ":" .. cursor[2]
end

local check

-- --remote-expr prints booleans as v:true or 1, so return a string that bash can compare.
function M.check(cond)
	return tostring(check(cond))
end

check = function(cond)
	if cond == "picker" then
		return open_picker() ~= nil
	elseif cond == "no-picker" then
		return open_picker() == nil
	elseif cond == "float" then
		return any_float()
	elseif cond == "lsp" then
		-- Linters such as null-ls attach first, so wait for a client that can actually jump to definitions
		return #vim.lsp.get_clients({
			bufnr = vim.api.nvim_win_get_buf(code_win()),
			method = "textDocument/definition",
		}) > 0
	elseif vim.startswith(cond, "file:") then
		local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(code_win()))
		return name:find(cond:sub(6), 1, true) ~= nil
	elseif vim.startswith(cond, "line:") then
		return vim.api.nvim_win_get_cursor(code_win())[1] == tonumber(cond:sub(6))
	elseif vim.startswith(cond, "cword:") then
		return cword() == cond:sub(7)
	end
	error("unknown condition: " .. cond)
end

function M.cword()
	return cword()
end

-- Whether the current line of the code window matches a Vim regex. Used to tell whether a search landed.
function M.line_matches(pattern)
	local win = code_win()
	local line = vim.api.nvim_buf_get_lines(
		vim.api.nvim_win_get_buf(win),
		vim.api.nvim_win_get_cursor(win)[1] - 1,
		vim.api.nvim_win_get_cursor(win)[1],
		false
	)[1] or ""
	return tostring(vim.fn.match(line, pattern) >= 0)
end

-- "<first> <last> <height>" of the code window, for `seatmate-nv annotate`.
function M.view()
	local win = code_win()
	local r = visible_range(win)
	return r[1] .. " " .. r[2] .. " " .. vim.api.nvim_win_get_height(win)
end

-- Scrolls the code window so lines first..last are visible, centred when they fit, without moving the cursor.
-- The cursor stays where it is as long as it can stay on screen; when the range and the cursor cannot both be
-- shown, the range wins and nvim moves the cursor into the view.
-- Screen rows that buffer lines a..b take in the window, including wrapped lines and the virtual lines of callouts
-- under them
local function rows(win, a, b)
	if b < a then
		return 0
	end
	return vim.api.nvim_win_text_height(win, { start_row = a - 1, end_row = b - 1 }).all
end

-- Whether lines first..last, with their callouts, fit in the code window
function M.rows_fit(first, last)
	local win = code_win()
	return tostring(rows(win, tonumber(first), tonumber(last)) <= vim.api.nvim_win_get_height(win))
end

function M.scroll_into_view(first, last)
	local win = code_win()
	local s, e = tonumber(first), tonumber(last)
	local h = vim.api.nvim_win_get_height(win)
	local cursor = vim.api.nvim_win_get_cursor(win)[1]
	local top = s
	local need = rows(win, s, e)
	if need <= h then
		-- Candidates keep s..e on screen: top <= s and rows(top..e) <= h. Prefer the one that centres the range,
		-- and among those keep the cursor on screen when possible, so the next `go` starts from where it was.
		local want_above = math.floor((h - need) / 2)
		local best, best_cost
		for t = s, 1, -1 do
			if rows(win, t, e) > h then
				break
			end
			local cost = math.abs(rows(win, t, s - 1) - want_above)
			local cursor_on = cursor >= t and rows(win, t, cursor) <= h
			if not cursor_on then
				cost = cost + 10000
			end
			if best_cost == nil or cost < best_cost then
				best, best_cost = t, cost
			end
		end
		top = best or s
	end
	-- If the cursor cannot stay on screen, nvim would scroll the range away to keep it visible. The range wins:
	-- move the cursor to the nearest line that is on screen.
	-- topfill = 0: the callout of the line just above `top` would otherwise show as filler at the top of the window,
	-- detached from its line and looking as if it belonged to the line below it
	local view = { topline = top, topfill = 0 }
	local count = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
	local bottom = top
	while bottom < count and rows(win, top, bottom + 1) <= h do
		bottom = bottom + 1
	end
	if cursor < top or cursor > bottom then
		view.lnum = math.min(math.max(cursor, top), bottom)
	end
	vim.api.nvim_win_call(win, function()
		vim.fn.winrestview(view)
	end)
	return top
end

-- Splits s into pieces at most `width` display cells wide
local function wrap(s, width)
	local pieces, cur = {}, ""
	for _, ch in ipairs(vim.fn.split(s, "\\zs")) do
		if vim.fn.strdisplaywidth(cur .. ch) > width then
			table.insert(pieces, cur)
			cur = ""
		end
		cur = cur .. ch
	end
	if cur ~= "" then
		table.insert(pieces, cur)
	end
	return pieces
end

-- Wraps text to `width` cells at spaces; a word longer than the width is split. A literal "\n" starts a new line,
-- so a note can have short paragraphs.
local function wrap_words(text, width)
	local out = {}
	for _, para in ipairs(vim.split(text, "\\n", { plain = true })) do
		local cur = ""
		for word in para:gmatch("%S+") do
			local candidate = cur == "" and word or (cur .. " " .. word)
			if vim.fn.strdisplaywidth(candidate) <= width then
				cur = candidate
			else
				if cur ~= "" then
					table.insert(out, cur)
				end
				if vim.fn.strdisplaywidth(word) > width then
					local pieces = wrap(word, width)
					for i = 1, #pieces - 1 do
						table.insert(out, pieces[i])
					end
					cur = pieces[#pieces]
				else
					cur = word
				end
			end
		end
		table.insert(out, cur)
	end
	return out
end

-- Draws a note as a callout: a rounded box on virtual lines directly under the code line, indented like the code,
-- wrapped to the window width. Notes carry the step's explanation, so they are often a sentence or two; a box under
-- the line reads like a speech bubble and is never cut off at the window edge the way end-of-line text is.
-- `number` (optional) is the reading order within the step; it is drawn in the top border (`╭─ 2 ───╮`), where it
-- stays in place however the text wraps. `first` (optional) is the first line of the note's range; `line` is its
-- last line, under which the callout hangs.
function M.note(line, text, number, first)
	ensure_hl()
	local win = code_win()
	local buf = vim.api.nvim_win_get_buf(win)
	-- A line past the end of the file (the agent miscounted, or the wrong file is open) would raise and abort the
	-- whole annotate call; put the note on the last line instead
	local count = vim.api.nvim_buf_line_count(buf)
	line = math.min(tonumber(line), count)
	first = math.min(tonumber(first) or line, line)
	local code = vim.api.nvim_buf_get_lines(buf, line - 1, line, false)[1] or ""

	-- Record what the note is anchored to, so `state` can show it and the agent can see a wrong line number at once
	-- (e.g. a number taken from a diff hunk header instead of the file)
	local function snippet(l)
		local t = vim.trim(vim.api.nvim_buf_get_lines(buf, l - 1, l, false)[1] or "")
		return #t > 60 and (vim.fn.strcharpart(t, 0, 59) .. "…") or t
	end
	_G.seatmate_anchors = _G.seatmate_anchors or {}
	local anchor = {
		n = tonumber(number) or (#_G.seatmate_anchors + 1),
		lines = first == line and tostring(line) or (first .. "-" .. line),
		text = snippet(first),
	}
	if first ~= line then
		anchor.last_text = snippet(line)
	end
	table.insert(_G.seatmate_anchors, anchor)
	local textoff = vim.fn.getwininfo(win)[1].textoff
	-- -1: the last column of the window is not usable for virtual text
	local width = vim.api.nvim_win_get_width(win) - textoff - 1

	-- Keep at least half the window for the box even on deeply indented lines
	local indent = math.min(vim.fn.strdisplaywidth(code:match("^%s*")), math.floor(width / 2))
	local inner = math.max(width - indent - 4, 10) -- "│ " + text + " │"
	local pieces = wrap_words(text, inner)
	local label = (number and number ~= "") and (" " .. number .. " ") or ""
	-- The border must be wide enough for "─ N " plus at least one more "─"
	local w = math.max(0, vim.fn.strdisplaywidth(label))
	for _, p in ipairs(pieces) do
		w = math.max(w, vim.fn.strdisplaywidth(p))
	end
	local pad = { string.rep(" ", indent) }
	local top
	if label ~= "" then
		top = {
			pad,
			{ "╭─", "SeatmateCallout" },
			{ label, "SeatmateCalloutNumber" },
			{ string.rep("─", w + 1 - vim.fn.strdisplaywidth(label)) .. "╮", "SeatmateCallout" },
		}
	else
		top = { pad, { "╭" .. string.rep("─", w + 2) .. "╮", "SeatmateCallout" } }
	end
	local lines = { top }
	for _, p in ipairs(pieces) do
		table.insert(lines, {
			pad,
			{ "│ ", "SeatmateCallout" },
			{ p .. string.rep(" ", w - vim.fn.strdisplaywidth(p)), "SeatmateNote" },
			{ " │", "SeatmateCallout" },
		})
	end
	table.insert(lines, { pad, { "╰" .. string.rep("─", w + 2) .. "╯", "SeatmateCallout" } })
	vim.api.nvim_buf_set_extmark(buf, ns, line - 1, 0, { virt_lines = lines })
	return true
end

-- Marks the ranges of one annotate call in the sign column, given as "s-e" strings. The glyph of each line is
-- decided from all ranges together, so every multi-line range reads as a closed bracket:
--   ┌ where a multi-line range starts, else └ where one ends, else │ inside one,
--   and ▶ only for a single-line range that is not inside a multi-line one.
-- So a one-line note on the first or last line of a bigger range does not break its ┌ / └, and adjacent ranges
-- (one ends on 6, the next starts on 7) each keep their own └ and ┌.
function M.hl_ranges(...)
	ensure_hl()
	local win = code_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local count = vim.api.nvim_buf_line_count(buf)
	if vim.wo[win].signcolumn == "no" then
		vim.wo[win].signcolumn = "auto"
	end
	local starts, ends, inside, single = {}, {}, {}, {}
	for _, r in ipairs({ ... }) do
		local a, b = r:match("^(%d+)%-(%d+)$")
		-- Clamp to the file so a range past the end still marks what exists instead of raising
		local s, e = math.min(tonumber(a), count), math.min(tonumber(b), count)
		if s == e then
			single[s] = true
		else
			starts[s], ends[e] = true, true
			for l = s, e do
				inside[l] = true
			end
		end
	end
	local glyphs = {}
	for l in pairs(inside) do
		glyphs[l] = starts[l] and "┌" or ends[l] and "└" or "│"
	end
	for l in pairs(single) do
		glyphs[l] = glyphs[l] or "▶"
	end
	for l, mark in pairs(glyphs) do
		vim.api.nvim_buf_set_extmark(buf, ns, l - 1, 0, {
			sign_text = mark,
			sign_hl_group = "SeatmateRange",
			number_hl_group = "SeatmateRangeNr",
			-- Above git and diagnostic signs, so the bracket is not hidden when the sign column has one slot
			priority = 200,
		})
	end
	return true
end

-- One range on its own (kept for callers outside annotate)
function M.hl(first, last)
	return M.hl_ranges(first .. "-" .. last)
end

-- "1 → 14: monthlySalary MonthlySalary; 2 → 18-21: if err := … " for annotate's summary line
function M.anchor_summary()
	local parts = {}
	for _, a in ipairs(_G.seatmate_anchors or {}) do
		table.insert(parts, a.n .. " → " .. a.lines .. ": " .. a.text)
	end
	return table.concat(parts, "; ")
end

function M.clear()
	-- `annotate` starts with clear, so the first annotate also ends the "preparing" notice
	preparing_clear()
	_G.seatmate_anchors = nil
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) then
			vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
		end
	end
	return true
end

function M.preparing_show()
	vim.api.nvim_set_hl(0, "SeatmatePreparing", { default = true, link = "DiagnosticInfo" })
	preparing_clear()
	local win = code_win()
	local text = " seatmate: preparing the tour… "
	local width = vim.fn.strdisplaywidth(text)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].filetype = "seatmate-preparing"
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, { text })
	vim.api.nvim_buf_add_highlight(buf, -1, "SeatmatePreparing", 0, 0, -1)
	local pr = { buf = buf }
	pr.win = vim.api.nvim_open_win(buf, false, {
		relative = "win",
		win = win,
		anchor = "SE",
		row = vim.api.nvim_win_get_height(win),
		col = vim.api.nvim_win_get_width(win),
		width = width,
		height = 1,
		style = "minimal",
		border = "rounded",
		focusable = false,
		zindex = 45,
		noautocmd = true,
	})
	_G.seatmate_preparing = pr
	-- Safety net: if the agent stops before showing anything, the notice must not stay forever
	vim.defer_fn(function()
		if _G.seatmate_preparing == pr then
			preparing_clear()
		end
	end, PREPARING_TIMEOUT_MS)
	return true
end

function M.preparing_clear()
	preparing_clear()
	return true
end

function M.close_floats()
	-- `reset` also ends the "preparing" notice; the route map and the overview stay
	preparing_clear()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if is_float(win) and not is_map_win(win) and vim.api.nvim_win_is_valid(win) then
			pcall(vim.api.nvim_win_close, win, true)
		end
	end
	if vim.api.nvim_get_mode().mode ~= "n" then
		vim.cmd("stopinsert")
	end
	return true
end

function M.leader()
	return vim.g.mapleader or "\\"
end

function M.version_ok()
	return tostring(vim.fn.has("nvim-0.10") == 1)
end

-- "<file>:<line> <excerpt of the body>". Keymaps defined as Lua functions have no rhs text, so the body is the
-- only way to tell what they do (e.g. which picker they open).
local function fn_source(fn)
	local info = debug.getinfo(fn, "S")
	local src = info.source:gsub("^@", "")
	local loc = vim.fn.fnamemodify(src, ":~") .. ":" .. info.linedefined
	local f = io.open(src, "r")
	if not f or info.linedefined <= 0 then
		return loc
	end
	local body, n = {}, 0
	for line in f:lines() do
		n = n + 1
		if n > info.linedefined and n < info.lastlinedefined then
			line = line:gsub("%-%-.*$", ""):gsub("^%s+", "")
			if line ~= "" then
				table.insert(body, line)
			end
		end
		if n >= info.lastlinedefined then
			break
		end
	end
	f:close()
	local excerpt = table.concat(body, " ")
	if #excerpt > 120 then
		excerpt = excerpt:sub(1, 120) .. "…"
	end
	return excerpt ~= "" and (loc .. " " .. excerpt) or loc
end

local function relevant(lhs, text)
	if lhs:find("<Plug>", 1, true) then
		return false
	end
	-- Short keys without a leader override built-in motions (e.g. `f` mapped to hop.nvim), so always keep them.
	if #lhs <= 2 and not lhs:find(" ", 1, true) then
		return true
	end
	text = text:lower()
	for _, k in ipairs(KEYWORDS) do
		if text:find(k, 1, true) then
			return true
		end
	end
	return false
end

local function installed_pickers()
	local lazy_names = {}
	local ok, cfg = pcall(require, "lazy.core.config")
	if ok then
		for name in pairs(cfg.plugins) do
			lazy_names[name] = true
		end
	end
	local result = {}
	for _, p in ipairs(KNOWN_PICKERS) do
		local found = package.loaded[p.mod] ~= nil
			or #vim.api.nvim_get_runtime_file("lua/" .. p.mod:gsub("%.", "/") .. "/init.lua", false) > 0
			or #vim.api.nvim_get_runtime_file("lua/" .. p.mod:gsub("%.", "/") .. ".lua", false) > 0
		for _, n in ipairs(p.lazy) do
			found = found or lazy_names[n] == true
		end
		if found then
			table.insert(result, p.name)
		end
	end
	return result
end

-- Writes lhs the way a user would type it: leading leader characters become <leader>, the rest keytrans().
local function readable_lhs(lhs, leader)
	local prefix = ""
	while leader ~= "" and vim.startswith(lhs, leader) do
		prefix = prefix .. "<leader>"
		lhs = lhs:sub(#leader + 1)
	end
	-- nvim_get_keymap already returns the rest in Vim notation (<C-D>), so leave it as is
	return prefix .. lhs
end

local function shorten(s, n)
	s = (s or ""):gsub("%s+", " ")
	if #s > n then
		return s:sub(1, n) .. "…"
	end
	return s
end

-- Everything Claude needs to work out which key does what in this user's nvim, as compact text.
-- `all` = "1" disables the keyword filter. `global_only` = "1" leaves out buffer-local maps; `seatmate-nv` hashes that output
-- to key the action cache, so the cache does not change with the filetype of the current buffer.
function M.keymaps(all, global_only)
	all = all == "1"
	global_only = global_only == "1"
	local leader = M.leader()
	local buf = vim.api.nvim_win_get_buf(code_win())
	local lines = {
		"leader: " .. vim.fn.keytrans(leader),
		"pickers installed: " .. table.concat(installed_pickers(), ", "),
		"",
		"# normal-mode keymaps (lhs<TAB>desc | rhs or callback source)",
	}

	local function what(desc, rhs, callback)
		local parts = {}
		if desc and desc ~= "" then
			table.insert(parts, desc)
		end
		if rhs and rhs ~= "" then
			table.insert(parts, rhs)
		elseif callback then
			table.insert(parts, callback)
		end
		return shorten(table.concat(parts, " | "), 200)
	end

	local function add(m, scope)
		-- Built-in default mappings (`Y`, `&`, ...) document themselves as ":help ..."
		if m.desc and vim.startswith(m.desc, ":help") then
			return
		end
		local cb = m.callback and fn_source(m.callback) or nil
		-- nvim's own default mappings (`[q`, `]b`, ...) are defined in the runtime, not by the user. Keep the LSP ones
		-- (`grr`, `gri`, `K`, ...): they are what hover/references/implementations fall back to when the user has
		-- not mapped their own
		if
			m.callback
			and debug.getinfo(m.callback, "S").source:match("^@?vim/")
			and not (m.desc or ""):find("lsp", 1, true)
		then
			return
		end
		-- which-key registers prefix triggers that only open its popup
		if m.desc and vim.startswith(m.desc, "which-key-trigger") then
			return
		end
		local text = what(m.desc, m.rhs, cb)
		if all or relevant(m.lhs, text) then
			table.insert(lines, readable_lhs(m.lhs, leader) .. "\t" .. text .. (scope == "buffer" and " [buffer]" or ""))
		end
	end
	for _, m in ipairs(vim.api.nvim_get_keymap("n")) do
		add(m, "global")
	end
	if not global_only then
		for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
			add(m, "buffer")
		end
	end

	-- lazy.nvim registers a stub keymap for plugins that are not loaded yet; the real rhs is only in the spec.
	-- Loaded plugins already show up above, so only list the ones not loaded yet.
	local ok, cfg = pcall(require, "lazy.core.config")
	if ok then
		local pending = {}
		for name, p in pairs(cfg.plugins) do
			if not (p._ and p._.loaded) and type(p.keys) == "table" then
				for _, k in ipairs(p.keys) do
					local lhs, rhs, cb, desc, mode
					if type(k) == "string" then
						lhs, mode = k, "n"
					elseif type(k) == "table" then
						lhs, desc, mode = k[1], k.desc, k.mode or "n"
						if type(k[2]) == "string" then
							rhs = k[2]
						elseif type(k[2]) == "function" then
							cb = fn_source(k[2])
						end
					end
					if type(mode) == "table" then
						mode = vim.tbl_contains(mode, "n") and "n" or ""
					end
					if lhs and mode == "n" then
						local text = what(desc, rhs, cb)
						if all or relevant(lhs, name .. " " .. text) then
							table.insert(pending, lhs .. "\t" .. text .. " [" .. name .. ", not loaded yet]")
						end
					end
				end
			end
		end
		if #pending > 0 then
			table.sort(pending)
			table.insert(lines, "")
			table.insert(lines, "# keys of lazy.nvim plugins not loaded yet (lhs as written in the spec)")
			vim.list_extend(lines, pending)
		end
	end

	local cmds = {}
	for name, c in pairs(vim.api.nvim_get_commands({ builtin = false })) do
		local def = shorten(c.definition, 100)
		if all or relevant("<long>", name .. " " .. def) then
			table.insert(cmds, name .. "\t" .. def)
		end
	end
	table.sort(cmds)
	table.insert(lines, "")
	table.insert(lines, "# user commands (name<TAB>definition)")
	vim.list_extend(lines, cmds)
	return table.concat(lines, "\n")
end

-- Route map: a small float in a corner of the code window that lists the tour's steps, marks the current one, and
-- shows what the current step calls. It stays open across steps and buffer switches until map_clear().

local map_ns = vim.api.nvim_create_namespace("seatmate_map")

local function truncate(s, width)
	if vim.fn.strdisplaywidth(s) <= width then
		return s
	end
	local out = ""
	for _, ch in ipairs(vim.fn.split(s, "\\zs")) do
		if vim.fn.strdisplaywidth(out .. ch) > width - 1 then
			break
		end
		out = out .. ch
	end
	return out .. "…"
end

local function map_render()
	local st = map_state()
	if not st.items then
		return
	end
	local win = code_win()
	local ww, wh = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
	if st.hidden then
		if st.win and vim.api.nvim_win_is_valid(st.win) then
			vim.api.nvim_win_close(st.win, true)
		end
		st.win = nil
		return
	end

	local limit = math.max(24, math.floor(ww * 0.4))
	-- current_row stays nil for step 0 (route shown before the overview): nothing is marked yet
	local lines, current_row = {}, nil
	for i, item in ipairs(st.items) do
		table.insert(lines, (i == st.current and "▶" or " ") .. i .. " " .. item)
		if i == st.current then
			current_row = #lines
			for j, callee in ipairs(st.calls) do
				table.insert(lines, (j == #st.calls and "   └→ " or "   ├→ ") .. callee)
			end
		end
	end
	local width = vim.fn.strdisplaywidth(st.title) + 2
	for k, l in ipairs(lines) do
		lines[k] = truncate(l, limit)
		width = math.max(width, vim.fn.strdisplaywidth(lines[k]))
	end
	width = math.min(width, limit)

	if not (st.buf and vim.api.nvim_buf_is_valid(st.buf)) then
		st.buf = vim.api.nvim_create_buf(false, true)
		vim.bo[st.buf].filetype = "seatmate-map"
	end
	vim.api.nvim_buf_set_lines(st.buf, 0, -1, false, lines)
	vim.api.nvim_buf_clear_namespace(st.buf, map_ns, 0, -1)
	if current_row then
		vim.api.nvim_buf_set_extmark(st.buf, map_ns, current_row - 1, 0, { line_hl_group = "SeatmateMapCurrent" })
	end

	local bottom = st.corner == "bottom"
	local cfg = {
		relative = "win",
		win = win,
		anchor = bottom and "SE" or "NE",
		row = bottom and wh or 0,
		col = ww,
		width = width,
		height = #lines,
		style = "minimal",
		border = "rounded",
		title = " " .. st.title .. " ",
		title_pos = "left",
		focusable = false,
		zindex = 40,
	}
	if st.win and vim.api.nvim_win_is_valid(st.win) then
		vim.api.nvim_win_set_config(st.win, cfg)
	else
		cfg.noautocmd = true
		st.win = vim.api.nvim_open_win(st.buf, false, cfg)
		vim.wo[st.win].wrap = false
	end
	-- Size including the border, used to decide whether the map covers annotated lines
	st.width, st.height = width + 2, #lines + 2
end

-- map_set(title, current, step1, step2, ..., "--", callee1, callee2, ...)
function M.map_set(title, current, ...)
	preparing_clear()
	-- `map` with step 0 shows the route before the overview; any real step means step 1 has started and the
	-- overview has done its job
	if (tonumber(current) or 0) >= 1 then
		M.overview_clear()
	end
	vim.api.nvim_set_hl(0, "SeatmateMapCurrent", { default = true, link = "DiagnosticInfo" })
	local st = map_state()
	st.title, st.current, st.items, st.calls = title, tonumber(current), {}, {}
	local target = st.items
	for _, a in ipairs({ ... }) do
		if a == "--" then
			target = st.calls
		else
			table.insert(target, a)
		end
	end
	map_render()
	return true
end

function M.map_clear()
	local st = map_state()
	if st.win and vim.api.nvim_win_is_valid(st.win) then
		vim.api.nvim_win_close(st.win, true)
	end
	_G.seatmate_map = nil
	return true
end

-- Keeps the map off the annotated lines first..last: move it to the other corner, or hide it until the next step
-- when both corners would cover them. A line is covered when it is in the rows the map occupies and its text plus
-- its end-of-line note reaches under the map.
function M.map_avoid(first, last)
	local st = map_state()
	if not st.items then
		return "none"
	end
	local win = code_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local ww, wh = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
	local top = visible_range(win)[1]
	local textoff = vim.fn.getwininfo(win)[1].textoff
	st.hidden = false
	map_render()

	local function covers(corner)
		local from = corner == "bottom" and wh - st.height or 0
		local to = from + st.height - 1
		local function hit(row, used)
			return row >= from and row <= to and used > ww - st.width
		end
		local win_row = vim.fn.win_screenpos(win)[1]
		for l = tonumber(first), tonumber(last) do
			-- Screen row of the line inside the window; callouts above it push it down, so l - top is not enough
			local sp = vim.fn.screenpos(win, l, 1).row
			local row = sp > 0 and (sp - win_row) or (l - top)
			local text = vim.api.nvim_buf_get_lines(buf, l - 1, l, false)[1] or ""
			local used = textoff + vim.fn.strdisplaywidth(text)
			for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, { l - 1, 0 }, { l - 1, -1 }, { details = true })) do
				for _, chunk in ipairs(m[4].virt_text or {}) do
					used = used + vim.fn.strdisplaywidth(chunk[1])
				end
				-- Notes too wide for the end of the line are drawn on virtual lines under it (see M.note)
				for k, vl in ipairs(m[4].virt_lines or {}) do
					local w = textoff
					for _, chunk in ipairs(vl) do
						w = w + vim.fn.strdisplaywidth(chunk[1])
					end
					if hit(row + k, w) then
						return true
					end
				end
			end
			if hit(row, used) then
				return true
			end
		end
		return false
	end

	local corner = st.corner or "top"
	local other = corner == "top" and "bottom" or "top"
	if covers(corner) then
		if covers(other) then
			st.hidden = true
		else
			st.corner = other
		end
	end
	map_render()
	return st.hidden and "hidden" or (st.corner or "top")
end

-- The candidate the open picker has selected, as text (a path for file pickers). Used by `seatmate-nv open` to
-- check the first candidate before pressing <CR>. Empty when no picker is open or the picker is not supported.
function M.picker_selection()
	local name = open_picker()
	if name == "telescope" then
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			local buf = vim.api.nvim_win_get_buf(win)
			if vim.bo[buf].filetype == "TelescopePrompt" then
				local ok, picker = pcall(require("telescope.actions.state").get_current_picker, buf)
				local entry = ok and picker and picker:get_selection()
				if entry then
					return entry.path or entry.filename or (type(entry.value) == "string" and entry.value) or ""
				end
			end
		end
	elseif name == "snacks" then
		local ok, pickers = pcall(function()
			return Snacks.picker.get()
		end)
		local item = ok and pickers and pickers[1] and pickers[1]:current()
		if item then
			return item.file or item.text or ""
		end
	elseif name then
		-- fzf-lua and others draw the list as text and mark the selected line with a pointer (▌, >, ❯, ➤).
		-- The first line is the prompt, which can start with ">" too, so it is skipped.
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			local buf = vim.api.nvim_win_get_buf(win)
			if is_float(win) and not is_map_win(win) then
				for i, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
					local sel = i > 1 and (l:match("^▌%s*(.-)%s*$") or l:match("^[>❯➤]%s+(.-)%s*$"))
					if sel and sel ~= "" then
						return sel
					end
				end
			end
		end
	end
	return ""
end

-- Command that opens a file picker when the action table has no find_file key: the first installed picker in
-- the order of references/pickers.md. Empty when no picker is installed.
function M.picker_open_command()
	local commands = {
		telescope = ":Telescope find_files<CR>",
		["fzf-lua"] = ":FzfLua files<CR>",
		snacks = ":lua Snacks.picker.files()<CR>",
		["mini.pick"] = ":Pick files<CR>",
	}
	for _, name in ipairs(installed_pickers()) do
		if commands[name] then
			return commands[name]
		end
	end
	return ""
end

-- Overview ("step 0"): a centred float with the whole picture before step 1 — what the flow or change is for, the
-- main pieces and how they relate (a small diagram), and what to watch for. Larger than the route map. Lines are
-- word-wrapped, except lines that already fit, so a small diagram keeps its shape. Closed by overview_clear, and
-- automatically by the first `map` or `annotate` of step 1.
function M.overview_set(title, ...)
	vim.api.nvim_set_hl(0, "SeatmateOverviewTitle", { default = true, bold = true, link = "DiagnosticInfo" })
	preparing_clear()
	M.overview_clear()
	local win = code_win()
	local ww, wh = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
	local max_w = math.max(30, math.floor(ww * 0.8) - 4)
	local lines = {}
	for _, l in ipairs({ ... }) do
		if vim.fn.strdisplaywidth(l) <= max_w then
			table.insert(lines, l)
		else
			local indent = l:match("^%s*")
			for _, piece in ipairs(wrap_words(l, max_w - #indent)) do
				table.insert(lines, indent .. piece)
			end
		end
	end
	local width = vim.fn.strdisplaywidth(title) + 4
	for _, l in ipairs(lines) do
		width = math.max(width, vim.fn.strdisplaywidth(l))
	end
	-- One blank column on each side reads better than text touching the border
	local padded = {}
	for _, l in ipairs(lines) do
		table.insert(padded, " " .. l)
	end
	width = math.min(width + 2, ww - 2)
	local height = math.max(1, math.min(#padded, wh - 2))
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].filetype = "seatmate-overview"
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, padded)
	local ov = { buf = buf }
	ov.win = vim.api.nvim_open_win(buf, false, {
		relative = "win",
		win = win,
		row = math.max(0, math.floor((wh - height) / 2) - 1),
		col = math.max(0, math.floor((ww - width) / 2) - 1),
		width = width,
		height = height,
		style = "minimal",
		border = "rounded",
		title = { { " " .. title .. " ", "SeatmateOverviewTitle" } },
		title_pos = "center",
		focusable = false,
		zindex = 45,
		noautocmd = true,
	})
	vim.wo[ov.win].wrap = false
	_G.seatmate_overview = ov
	return true
end

function M.overview_clear()
	local ov = _G.seatmate_overview
	if ov and ov.win and vim.api.nvim_win_is_valid(ov.win) then
		vim.api.nvim_win_close(ov.win, true)
	end
	_G.seatmate_overview = nil
	return true
end

return M
