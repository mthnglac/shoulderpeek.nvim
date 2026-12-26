local M = {}

--- What `setup` takes. Everything is optional; its own documentation says what each option does.
---@class shoulderpeek.Options
---@field width? number share of the screen (default: 0.8)
---@field height? number share of the screen; less when that would cover the line you peek from (default: 0.6)
---@field min_height? integer lines (default: 12)
---@field list_width? number share of the window (default: 0.35)
---@field border? string|string[] as in `nvim_open_win()` (default: "rounded")
---@field zindex? integer as in `nvim_open_win()` (default: 45)
---@field hints? boolean show the keys at the bottom of the window (default: true)
---@field copy_path? "relative"|"absolute" relative to the current directory, or not (default: "relative")
---@field keys? shoulderpeek.Keys

--- One key, several, or false for none.
---@alias shoulderpeek.Key string|string[]|false

--- Keys inside the window.
---@class shoulderpeek.Keys
---@field close? shoulderpeek.Key (default: "q")
---@field back? shoulderpeek.Key to the place before (default: "<C-o>")
---@field forward? shoulderpeek.Key (default: "<C-i>")
---@field open? shoulderpeek.Key open the file in the window you came from (default: "<CR>")
---@field vsplit? shoulderpeek.Key open it beside (default: "<C-v>")
---@field split? shoulderpeek.Key open it below (default: "<C-x>")
---@field tab? shoulderpeek.Key open it in a tab (default: "<C-t>")
---@field copy? shoulderpeek.Key copy `path:line`, or the selected lines (default: "Y")
---@field focus_list? shoulderpeek.Key to the list (default: "<C-w>h")
---@field focus_code? shoulderpeek.Key to the code (default: "<C-w>l")
---@field callers? shoulderpeek.Key list only: who calls the selected one (default: "c")

--- A place in a file, as the list shows it.
---@class shoulderpeek.Item
---@field path string
---@field lnum integer from 1
---@field col integer from 0, counted in bytes
---@field end_col? integer where the marked name ends
---@field text string the line, without its indent
---@field label? string shown instead of the line: the name of a caller
---@field count? integer how often a caller uses the symbol
---@field caller? shoulderpeek.Caller the function the place is in

--- The function or test around a place.
---@class shoulderpeek.Caller
---@field name string
---@field lnum integer from 1
---@field col integer from 0, counted in bytes
---@field is_test? boolean a test has no name that something else could call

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
		forward = "<C-i>",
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

--- Merges the options into the defaults.
---@param options? shoulderpeek.Options
function M.setup(options)
	M.options = vim.tbl_deep_extend("force", DEFAULTS, options or {})
end

return M
