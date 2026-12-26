-- The places visited, like the history of a browser. Every function returns a new history.
local M = {}

---@class shoulderpeek.History
---@field entries shoulderpeek.Entry[]
---@field index integer the current one; 0 in an empty history

---@class shoulderpeek.Entry
---@field title string of the list
---@field items shoulderpeek.Item[]
---@field selected integer index of the item whose code is shown
---@field cursor? integer[]|false where the cursor was; false after another item was selected
---@field focus? "list"|"code" where the cursor was, for the way back

---@return shoulderpeek.History
function M.new()
	return { entries = {}, index = 0 }
end

---@param history shoulderpeek.History
---@return shoulderpeek.Entry
function M.current(history)
	return history.entries[history.index] --[[@as shoulderpeek.Entry]]
end

--- Adds a place after the current one; the ones ahead of it are gone, as in a browser.
---@param history shoulderpeek.History
---@param entry shoulderpeek.Entry
---@return shoulderpeek.History
function M.push(history, entry)
	local entries = vim.list_slice(history.entries, 1, history.index)
	entries[#entries + 1] = entry
	return { entries = entries, index = #entries }
end

--- Replaces fields of the current place.
---@param history shoulderpeek.History
---@param fields table
---@return shoulderpeek.History
function M.update(history, fields)
	local entries = vim.list_slice(history.entries)
	entries[history.index] = vim.tbl_extend("force", M.current(history), fields) --[[@as shoulderpeek.Entry]]
	return { entries = entries, index = history.index }
end

--- Goes back or forward.
---@param history shoulderpeek.History
---@param step integer back with -1, forward with 1
---@return shoulderpeek.History? moved nil when there is nothing in that direction
function M.move(history, step)
	local index = history.index + step
	if not history.entries[index] then
		return nil
	end
	return { entries = history.entries, index = index }
end

return M
