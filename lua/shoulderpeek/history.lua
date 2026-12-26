-- The places visited, like the history of a browser. Every function returns a new history.
local M = {}

function M.new()
	return { entries = {}, index = 0 }
end

function M.current(history)
	return history.entries[history.index]
end

--- Adds a place after the current one; the ones ahead of it are gone, as in a browser.
function M.push(history, entry)
	local entries = vim.list_slice(history.entries, 1, history.index)
	entries[#entries + 1] = entry
	return { entries = entries, index = #entries }
end

--- Replaces fields of the current place.
function M.update(history, fields)
	local entries = vim.list_slice(history.entries)
	entries[history.index] = vim.tbl_extend("force", entries[history.index], fields)
	return { entries = entries, index = history.index }
end

--- @return table|nil history, nil when there is nothing in that direction
function M.move(history, step)
	local index = history.index + step
	if not history.entries[index] then
		return nil
	end
	return { entries = history.entries, index = index }
end

return M
