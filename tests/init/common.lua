-- Shared minimal settings for the test nvim. Each picker config dofile()s this first.
vim.g.mapleader = " "
vim.opt.swapfile = false
vim.opt.shadafile = "NONE"
vim.opt.more = false

local M = {}

-- Plugins are cloned by tests/setup.sh into this directory
M.plugins = os.getenv("SEATMATE_TEST_PLUGINS") or (vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h") .. "/.test-plugins")

function M.add(name)
	local path = M.plugins .. "/" .. name
	if vim.fn.isdirectory(path) == 0 then
		error("plugin not found: " .. path .. " (run tests/setup.sh)")
	end
	vim.opt.rtp:prepend(path)
end

return M
