local buffers = require("shoulderpeek.buffers")

local M = {}

---@param location lsp.Location|lsp.LocationLink
---@return table|nil item { path, lnum, col, end_col, text }: line from 1, columns in bytes from 0
local function to_item(location, encoding, lines_of)
	local uri = location.targetUri or location.uri
	if not vim.startswith(uri, "file:") then
		return nil
	end
	local path = vim.uri_to_fname(uri)
	local range = location.targetSelectionRange or location.range
	local line = lines_of(path)[range.start.line + 1] or ""
	local function byte(position)
		return vim.str_byteindex(line, encoding, position.character, false)
	end
	return {
		path = path,
		lnum = range.start.line + 1,
		col = byte(range.start),
		end_col = range["end"].line == range.start.line and byte(range["end"]) or #line,
		text = vim.trim(line),
	}
end

local function collect(results)
	local items, seen, failure, lines_of = {}, {}, nil, buffers.reader()
	for client_id, response in pairs(results) do
		local client = vim.lsp.get_client_by_id(client_id)
		failure = failure or response.err or response.error
		local result = response.result or {}
		for _, location in ipairs(vim.islist(result) and result or { result }) do
			local item = to_item(location, client and client.offset_encoding or "utf-16", lines_of)
			local key = item and ("%s:%d:%d"):format(item.path, item.lnum, item.col)
			if item and not seen[key] then
				seen[key] = true
				items[#items + 1] = item
			end
		end
	end
	return items, failure and failure.message
end

--- Asks every language server of the window's buffer about the symbol under its cursor.
---@param method vim.lsp.protocol.Method.ClientToServer.Request such as "textDocument/definition"
---@param win integer
---@param done fun(items: shoulderpeek.Item[], problem: string?) `problem` says why there can be no answer
function M.locations(method, win, done)
	local buf = vim.api.nvim_win_get_buf(win)
	if #vim.lsp.get_clients({ bufnr = buf, method = method }) == 0 then
		done({}, "No language server for this file answers " .. method)
		return
	end
	vim.lsp.buf_request_all(buf, method, function(client)
		local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
		return vim.tbl_extend("force", params, { context = { includeDeclaration = false } })
	end, function(results)
		done(collect(results))
	end)
end

return M
