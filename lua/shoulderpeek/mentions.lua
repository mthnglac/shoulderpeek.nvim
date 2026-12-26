-- Where a name appears as text. Language servers miss uses in dynamic languages; ruby-lsp, for one, finds none
-- from the definition of a `module_function`. "Nothing calls it" would then be wrong, so this has the last word.
local M = {}

local LIMIT = 500

--- Searches the Git repository of a file for a whole word.
---@param word string
---@param path string a file of the project to search
---@param lnum integer line to leave out: the one the question was asked on
---@return shoulderpeek.Item[]
function M.find(word, path, lnum)
	local root = vim.fs.root(path, ".git")
	if not root or word == "" then
		return {}
	end
	local command = { "git", "grep", "-z", "-n", "--column", "-w", "-F", "-I", "--untracked", "-e", word }
	local result = vim.system(command, { cwd = root }):wait()
	local items = {}
	for line in vim.gsplit(result.stdout or "", "\n", { trimempty = true }) do
		local name, number, column, text = line:match("^(%Z+)%z(%d+)%z(%d+)%z(.*)$")
		local file = name and root .. "/" .. name
		if file and not (file == path and tonumber(number) == lnum) then
			items[#items + 1] = {
				path = file,
				lnum = tonumber(number),
				col = tonumber(column) - 1,
				end_col = tonumber(column) - 1 + #word,
				text = vim.trim(text),
			}
		end
		if #items == LIMIT then
			break
		end
	end
	return items
end

return M
