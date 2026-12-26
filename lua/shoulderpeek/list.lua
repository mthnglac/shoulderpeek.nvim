-- The list of results, grouped by file.
local M = {}

local NAMESPACE = vim.api.nvim_create_namespace("shoulderpeek_list")

local function icon_of(path)
	local ok, icons = pcall(require, "nvim-web-devicons")
	if not ok then
		return "", nil
	end
	local icon, highlight = icons.get_icon(vim.fs.basename(path), nil, { default = true })
	return icon .. " ", highlight
end

local function short(path)
	local relative = vim.fn.fnamemodify(path, ":.")
	return vim.startswith(relative, "/") and vim.fn.fnamemodify(path, ":~") or relative
end

--- Files in the order they are shown: the one you came from first.
function M.sort(items, origin_path)
	local sorted = vim.list_slice(items)
	table.sort(sorted, function(a, b)
		if a.path ~= b.path then
			if a.path == origin_path or b.path == origin_path then
				return a.path == origin_path
			end
			return a.path < b.path
		end
		return a.lnum == b.lnum and a.col < b.col or a.lnum < b.lnum
	end)
	return sorted
end

--- @return table { lines, marks, line_of (by item), item_at (by line) }
function M.render(items)
	local view = { lines = {}, marks = {}, line_of = {}, item_at = {} }
	local function add(chunks)
		local text = ""
		for _, chunk in ipairs(chunks) do
			if chunk[2] then
				view.marks[#view.marks + 1] = { #view.lines, #text, #text + #chunk[1], chunk[2] }
			end
			text = text .. chunk[1]
		end
		view.lines[#view.lines + 1] = text
	end
	local path
	for index, item in ipairs(items) do
		if item.path ~= path then
			path = item.path
			local icon, highlight = icon_of(path)
			local folder = vim.fs.dirname(short(path))
			add({
				{ icon, highlight },
				{ vim.fs.basename(path), "ShoulderpeekFile" },
				{ folder ~= "." and "  " .. folder or "", "ShoulderpeekFolder" },
			})
		end
		add({
			{ ("%5d  "):format(item.lnum), "ShoulderpeekLine" },
			{ item.label or item.text, item.label and "ShoulderpeekCaller" or nil },
			{ (item.count or 1) > 1 and ("  %d×"):format(item.count) or "", "ShoulderpeekFolder" },
		})
		view.line_of[index] = #view.lines
		view.item_at[#view.lines] = index
	end
	return view
end

function M.draw(buf, view)
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, view.lines)
	vim.bo[buf].modifiable = false
	vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
	for _, mark in ipairs(view.marks) do
		vim.api.nvim_buf_set_extmark(buf, NAMESPACE, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
	end
end

--- The cursor never rests on the name of a file: moving up it goes on to the item above, else below.
function M.nearest_item_line(view, line, previous)
	if view.item_at[line] then
		return line
	end
	if previous > line and view.item_at[line - 1] then
		return line - 1
	end
	return line + 1
end

return M
