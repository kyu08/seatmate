-- Neovim config for recording the README demo: kanagawa, telescope for every list (files, references,
-- implementations, symbols), noice for the `/` and `:` command line, and gopls.
-- Plugins come from tests/setup.sh and docs/demo/setup.sh (.test-plugins/).
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h")
local common = dofile(root .. "/tests/init/common.lua")
for _, name in ipairs({ "plenary.nvim", "telescope.nvim", "kanagawa.nvim", "nui.nvim", "noice.nvim" }) do
	common.add(name)
end

vim.o.termguicolors = true
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.cursorline = true
vim.o.laststatus = 2
vim.o.showmode = false
vim.o.ruler = false
vim.o.cmdheight = 0

-- Treesitter highlighting for Go: nvim ships no Go parser, so use an installed one (nvim-treesitter's parser dir
-- or ~/.local/share/nvim/site/parser/go.so) and nvim-treesitter's queries
local ts_runtime = common.plugins .. "/nvim-treesitter/runtime"
if vim.fn.isdirectory(ts_runtime) == 1 then
	vim.opt.rtp:prepend(ts_runtime)
end

require("kanagawa").setup({})
vim.cmd.colorscheme("kanagawa")

require("noice").setup({
	cmdline = { view = "cmdline_popup" },
	-- Only the command line popup; keep messages and LSP UI as plain nvim so the demo stays quiet
	messages = { enabled = false },
	notify = { enabled = false },
	lsp = { progress = { enabled = false }, hover = { enabled = false }, signature = { enabled = false } },
	presets = { command_palette = true },
})

require("telescope").setup({
	defaults = { layout_strategy = "horizontal", layout_config = { width = 0.85, height = 0.75 } },
})
local builtin = require("telescope.builtin")
vim.keymap.set("n", "<leader>ff", builtin.find_files, { desc = "Find files" })
vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
vim.keymap.set("n", "gr", builtin.lsp_references, { desc = "References (telescope)" })
vim.keymap.set("n", "gri", builtin.lsp_implementations, { desc = "Implementations (telescope)" })
vim.keymap.set("n", "gO", builtin.lsp_document_symbols, { desc = "Document symbols (telescope)" })

vim.api.nvim_create_autocmd("FileType", {
	pattern = "go",
	callback = function(ev)
		pcall(vim.treesitter.start, ev.buf, "go")
		vim.lsp.start({
			name = "gopls",
			cmd = { "gopls" },
			root_dir = vim.fs.root(ev.buf, { "go.mod" }),
		})
	end,
})
