-- Files are shown in their real buffers, so highlighting, LSP and git signs work as usual. The ones that were
-- loaded only for a peek are removed again, unless they were changed or opened in the meantime.
local M = {}

local loaded_here = {}

--- @return integer buffer
function M.load(path)
	local buf = vim.fn.bufadd(path)
	if vim.api.nvim_buf_is_loaded(buf) then
		return buf
	end
	loaded_here[buf] = true
	-- Another Nvim may have the file open; without this Nvim stops and asks what to do.
	local swap = vim.api.nvim_create_autocmd("SwapExists", {
		callback = function()
			vim.v.swapchoice = "o"
		end,
	})
	local ok, err = pcall(vim.fn.bufload, buf)
	vim.api.nvim_del_autocmd(swap)
	if not ok then
		vim.notify(("Cannot read %s: %s"):format(path, err), vim.log.levels.ERROR, { title = "shoulderpeek" })
	end
	return buf
end

function M.clean_up()
	for buf in pairs(loaded_here) do
		local keep = vim.api.nvim_buf_is_valid(buf)
			and (vim.bo[buf].modified or vim.bo[buf].buflisted or #vim.fn.win_findbuf(buf) > 0)
		if vim.api.nvim_buf_is_valid(buf) and not keep then
			vim.api.nvim_buf_delete(buf, {})
		end
	end
	loaded_here = {}
end

--- Returns a function that gives the lines of a file, with unsaved changes, and reads each file once.
function M.reader()
	local cache = {}
	return function(path)
		if not cache[path] then
			local buf = vim.fn.bufnr(("^%s$"):format(vim.fn.escape(path, "\\*?[]{}^$,")))
			if buf > 0 and vim.api.nvim_buf_is_loaded(buf) then
				cache[path] = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
			else
				cache[path] = vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
			end
		end
		return cache[path]
	end
end

return M
