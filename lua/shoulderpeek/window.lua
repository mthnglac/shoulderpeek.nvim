-- Places the peek next to the line it was started from, so that line stays visible.
local config = require("shoulderpeek.config")

local M = {}

local BORDER = 2 -- lines and columns a border takes

-- What the peek changes in the code window.
local STYLED = { "number", "relativenumber", "cursorline", "foldenable", "signcolumn", "winhighlight" }

--- @return table area { row, col, width, height }, including borders
function M.area(source_win)
	local options = config.options
	local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight - 1 -- the status line stays visible
	local width = math.min(columns, math.max(40, math.floor(columns * options.width)))
	local cursor = vim.api.nvim_win_get_cursor(source_win)
	local screen_row = vim.fn.screenpos(source_win, cursor[1], cursor[2] + 1).row
	local above, below = math.max(0, screen_row - 1), lines - screen_row
	local wanted = math.min(lines, math.max(options.min_height, math.floor(lines * options.height)))
	local go_down = below >= wanted or below >= above
	local height = math.min(wanted, math.max(go_down and below or above, math.min(options.min_height, lines)))
	local row = go_down and screen_row or screen_row - 1 - height
	return {
		row = math.max(0, math.min(row, lines - height)),
		col = math.floor((columns - width) / 2),
		width = width,
		height = height,
	}
end

--- @return table code, table|nil list: configurations for nvim_open_win
function M.split(area, with_list)
	local options = config.options
	local list_width = with_list and math.floor(area.width * options.list_width) or 0
	local function part(col, width)
		return {
			relative = "editor",
			row = area.row,
			col = col,
			width = math.max(1, width - BORDER),
			height = math.max(1, area.height - BORDER),
			border = options.border,
			zindex = options.zindex,
		}
	end
	return part(area.col + list_width, area.width - list_width), with_list and part(area.col, list_width) or nil
end

--- Opens a window, or moves the given one.
function M.place(win, buf, enter, placement)
	if win and vim.api.nvim_win_is_valid(win) then
		vim.api.nvim_win_set_config(win, placement)
		vim.api.nvim_win_set_buf(win, buf)
		return win
	end
	return vim.api.nvim_open_win(buf, enter, placement)
end

--- Sets options for this window only, not for windows opened later.
local function local_options(win)
	return setmetatable({}, {
		__newindex = function(_, name, value)
			vim.api.nvim_set_option_value(name, value, { win = win, scope = "local" })
		end,
	})
end

--- @return table the options of a window that `style_code` changes
function M.options_of(win)
	local values = {}
	for _, name in ipairs(STYLED) do
		values[name] = vim.api.nvim_get_option_value(name, { win = win })
	end
	return values
end

--- Nvim remembers the options a buffer was last shown with and uses them for its next window. So the ones of
--- the peek have to go before a buffer leaves it.
function M.unstyle(win, values)
	local options = local_options(win)
	for name, value in pairs(values) do
		options[name] = value
	end
end

function M.style_code(win)
	local options = local_options(win)
	options.number, options.relativenumber = true, false
	options.cursorline, options.foldenable = true, false
	options.signcolumn = "yes" -- gitsigns marks uncommitted lines here
	options.winhighlight = "NormalFloat:ShoulderpeekNormal,FloatBorder:ShoulderpeekBorder"
end

function M.style_list(win)
	local options = local_options(win)
	options.number, options.relativenumber = false, false
	options.cursorline, options.wrap, options.foldenable = true, false, false
	options.signcolumn, options.statuscolumn = "no", ""
	options.winhighlight = "NormalFloat:ShoulderpeekNormal,FloatBorder:ShoulderpeekBorder"
end

return M
