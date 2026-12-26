local M = {}

local DEFAULTS = {
	width = 0.8, -- share of the screen
	height = 0.6, -- share of the screen; less when that would cover the line you peek from
	min_height = 12, -- lines
	list_width = 0.35, -- share of the window
	border = "rounded",
	zindex = 45,
	hints = true, -- show the keys at the bottom of the window
	copy_path = "relative", -- "relative" to the current directory, or "absolute"
	-- Keys inside the window; a string, a list of strings, or false for none.
	keys = {
		close = "q",
		back = "<C-o>",
		forward = { "<C-i>", "<Tab>" }, -- most terminals send the same for both
		open = "<CR>",
		vsplit = "<C-v>",
		split = "<C-x>",
		tab = "<C-t>",
		copy = "Y",
		focus_list = "<C-w>h",
		focus_code = "<C-w>l",
		callers = "c", -- in the list only: who calls the selected one
	},
}

M.options = DEFAULTS

function M.setup(options)
	M.options = vim.tbl_deep_extend("force", DEFAULTS, options or {})
end

return M
