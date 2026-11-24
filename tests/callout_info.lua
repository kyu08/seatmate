-- Describes the seatmate callouts in the current buffer for tests/run.sh, as
-- "<callouts> <rows of the first> <first char of its top row> <first char of its bottom row> <widest row> <usable width>
-- <number@line,... in reading order, or ->"
local ns = vim.api.nvim_create_namespace("seatmate")
local marks = vim.tbl_filter(function(m)
	return m[4].virt_lines ~= nil
end, vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true }))
local win = vim.api.nvim_get_current_win()
local usable = vim.api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff - 1
if #marks == 0 then
	return "0 0 - - 0 " .. usable
end
local function text(vl)
	local s = ""
	for _, chunk in ipairs(vl) do
		s = s .. chunk[1]
	end
	return s
end
local vls = marks[1][4].virt_lines
local widest = 0
for _, m in ipairs(marks) do
	for _, vl in ipairs(m[4].virt_lines) do
		widest = math.max(widest, vim.fn.strdisplaywidth(text(vl)))
	end
end
local first = vim.fn.strcharpart(vim.trim(text(vls[1])), 0, 1)
local last = vim.fn.strcharpart(vim.trim(text(vls[#vls])), 0, 1)
-- "<number>@<line>" for numbered callouts, in reading order, e.g. "1@27,2@11"
local numbered = {}
for _, m in ipairs(marks) do
	local n = text(m[4].virt_lines[1]):match("╭─ (%d+) ")
	if n then
		table.insert(numbered, { tonumber(n), m[2] + 1 })
	end
end
table.sort(numbered, function(a, b)
	return a[1] < b[1]
end)
local order = {}
for _, p in ipairs(numbered) do
	table.insert(order, p[1] .. "@" .. p[2])
end
return table.concat({ #marks, #vls, first, last, widest, usable, #order > 0 and table.concat(order, ",") or "-" }, " ")
