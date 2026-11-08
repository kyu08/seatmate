-- The seatmate sign-column marks in the current buffer for tests/run.sh, as "<line><sign>,..." in line order,
-- e.g. "14┌,15│,16│,17└,23▶". Where two marks share a line, the one with the higher priority is listed.
local ns = vim.api.nvim_create_namespace("seatmate")
local best = {}
for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })) do
	local d = m[4]
	if d.sign_text then
		local line = m[2] + 1
		if not best[line] or d.priority > best[line].priority then
			best[line] = { sign = vim.trim(d.sign_text), priority = d.priority }
		end
	end
end
local lines = vim.tbl_keys(best)
table.sort(lines)
local out = {}
for _, l in ipairs(lines) do
	table.insert(out, l .. best[l].sign)
end
return table.concat(out, ",")
