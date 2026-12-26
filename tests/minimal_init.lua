-- Usage: nvim --headless -u tests/minimal_init.lua -c "PlenaryBustedDirectory tests/ { minimal_init = 'tests/minimal_init.lua' }"
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.env.PLENARY or vim.fn.stdpath("data") .. "/lazy/plenary.nvim")
vim.opt.swapfile = false
-- The tests copy text; keep it out of the clipboard of whoever runs them.
local copied = {}
local function copy(lines)
	copied = lines
end
local function paste()
	return copied
end
vim.g.clipboard = { name = "test", copy = { ["+"] = copy, ["*"] = copy }, paste = { ["+"] = paste, ["*"] = paste } }
vim.opt.shadafile = "NONE"
vim.cmd("runtime plugin/plenary.vim")
vim.cmd("runtime plugin/shoulderpeek.lua")
