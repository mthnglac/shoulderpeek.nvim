local M = {}

--- A project with files; returns its real path.
function M.project(files)
	local root = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/" .. vim.fn.rand()
	for name, lines in pairs(files) do
		vim.fn.mkdir(vim.fs.dirname(root .. "/" .. name), "p")
		vim.fn.writefile(lines, root .. "/" .. name)
	end
	vim.system({ "git", "init", "-q", root }):wait()
	return root
end

function M.location(path, lnum, col, length)
	return {
		uri = vim.uri_from_fname(path),
		range = {
			start = { line = lnum - 1, character = col },
			["end"] = { line = lnum - 1, character = col + length },
		},
	}
end

--- A language server inside Nvim. `answers` maps a method to a result, or to a function of the parameters.
function M.serve(root, answers)
	local capabilities = {
		textDocumentSync = 1,
		definitionProvider = answers["textDocument/definition"] ~= nil,
		referencesProvider = answers["textDocument/references"] ~= nil,
		declarationProvider = answers["textDocument/declaration"] ~= nil,
		typeDefinitionProvider = answers["textDocument/typeDefinition"] ~= nil,
		implementationProvider = answers["textDocument/implementation"] ~= nil,
	}
	local function cmd()
		local closing = false
		return {
			request = function(method, params, callback)
				local answer = method == "initialize" and { capabilities = capabilities } or answers[method]
				if type(answer) == "function" then
					answer = answer(params)
				end
				vim.schedule(function()
					callback(nil, answer)
				end)
				return true, 1
			end,
			notify = function()
				return true
			end,
			is_closing = function()
				return closing
			end,
			terminate = function()
				closing = true
			end,
		}
	end
	local function attach(buf)
		vim.lsp.start({ name = "fake", cmd = cmd, root_dir = root }, { bufnr = buf })
	end
	attach(0)
	vim.api.nvim_create_autocmd("BufReadPost", {
		group = vim.api.nvim_create_augroup("fake_server", { clear = true }),
		pattern = root .. "/*",
		callback = function(event)
			attach(event.buf)
		end,
	})
	assert(vim.wait(1000, function()
		local client = vim.lsp.get_clients({ bufnr = 0 })[1]
		return client ~= nil and client.initialized
	end))
end

function M.floats()
	return vim.tbl_filter(function(win)
		return vim.api.nvim_win_get_config(win).relative ~= ""
	end, vim.api.nvim_tabpage_list_wins(0))
end

function M.wait_for_floats(count)
	assert(
		vim.wait(1000, function()
			return #M.floats() == count
		end, 5),
		("expected %d windows, there are %d"):format(count, #M.floats())
	)
end

function M.press(keys)
	vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false)
end

--- File name, line and column under the cursor.
function M.here()
	local cursor = vim.api.nvim_win_get_cursor(0)
	return { vim.fs.basename(vim.api.nvim_buf_get_name(0)), cursor[1], cursor[2] }
end

--- Title of the current window as text.
function M.title()
	local text = ""
	for _, chunk in ipairs(vim.api.nvim_win_get_config(0).title or {}) do
		text = text .. chunk[1]
	end
	return text
end

function M.reset()
	require("shoulderpeek").close()
	for _, client in ipairs(vim.lsp.get_clients()) do
		client:stop(true)
	end
	vim.cmd("silent! tabonly | silent! only | silent! %bwipeout!")
end

return M
