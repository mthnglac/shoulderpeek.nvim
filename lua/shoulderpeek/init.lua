--- shoulderpeek.nvim: look at the code behind a symbol without leaving your position.
local buffers = require("shoulderpeek.buffers")
local callers = require("shoulderpeek.callers")
local config = require("shoulderpeek.config")
local lsp = require("shoulderpeek.lsp")
local mentions = require("shoulderpeek.mentions")
local session = require("shoulderpeek.session")
local spec = require("shoulderpeek.spec")

local M = {}

local HIGHLIGHTS = {
	ShoulderpeekNormal = "Normal",
	ShoulderpeekBorder = "FloatBorder",
	ShoulderpeekTitle = "Title",
	ShoulderpeekLibrary = "Special",
	ShoulderpeekModified = "WarningMsg",
	ShoulderpeekHint = "Comment",
	ShoulderpeekMatch = "Search",
	ShoulderpeekFile = "Directory",
	ShoulderpeekFolder = "Comment",
	ShoulderpeekLine = "LineNr",
	ShoulderpeekCaller = "Function",
}

local request = 0 -- a later question makes the answer to an earlier one unwanted

local function say(message, level)
	vim.notify(message, level or vim.log.levels.INFO, { title = "shoulderpeek" })
end

--- Asks the language servers and shows what they find.
---@param method vim.lsp.protocol.Method.ClientToServer.Request such as "textDocument/definition"
---@param title string of the list
---@param nothing string|fun(): table[], string, string what to say without results, or a second place to look
---@param transform? fun(items: shoulderpeek.Item[]): shoulderpeek.Item[]
local function ask(method, title, nothing, transform)
	local win = session.source_win()
	local asked_in = vim.api.nvim_get_current_win()
	request = request + 1
	local this = request
	lsp.locations(method, win, function(items, problem)
		if this ~= request or vim.api.nvim_get_current_win() ~= asked_in then
			return
		end
		local name, message = title, nothing
		if #items == 0 and type(nothing) == "function" then
			items, name, message = nothing()
		end
		local results = transform and transform(items) or items
		if #results > 0 then
			session.show(name, results)
		else
			session.stay()
			say(problem or message, problem and vim.log.levels.WARN)
		end
	end)
end

--- Shows where the symbol under the cursor is defined, in a window over your code. Several definitions come as
--- a list. Called inside the window it goes on from there, and `<C-o>` leads back.
---
--- ```lua
--- vim.keymap.set("n", "<Space>gpd", require("shoulderpeek").definition)
--- ```
---@see shoulderpeek.references
---@see shoulderpeek.resume
function M.definition()
	ask("textDocument/definition", "Definitions", "No definition found")
end

--- Shows where the symbol under the cursor is declared. Few language servers tell this apart from the definition.
---@see shoulderpeek.definition
function M.declaration()
	ask("textDocument/declaration", "Declarations", "No declaration found")
end

--- Shows the type of the symbol under the cursor: for a variable its class, not the line that sets it.
function M.type_definition()
	ask("textDocument/typeDefinition", "Type definitions", "No type definition found")
end

--- Shows what implements the interface or abstract method under the cursor.
function M.implementation()
	ask("textDocument/implementation", "Implementations", "No implementation found")
end

--- Looks for the name under the cursor as text, for when the language server finds no use of it.
local function as_text()
	local win = session.source_win()
	local path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
	local lnum = vim.api.nvim_win_get_cursor(win)[1]
	local word = vim.api.nvim_win_call(win, function()
		return vim.fn.expand("<cword>")
	end)
	return function()
		return mentions.find(word, path, lnum),
			("Mentions of %s"):format(word),
			("No use found, and %s appears nowhere else"):format(word)
	end
end

--- Lists every use of the symbol under the cursor, with the code beside the list. When the language server finds
--- none, the name is searched as text, and the list is called "Mentions".
---@see shoulderpeek.callers for one entry per function instead of one per use
function M.references()
	ask("textDocument/references", "References", as_text())
end

--- Lists the functions and tests that use the symbol under the cursor. Needs a Treesitter parser for the language;
--- uses outside of a function are shown as they are. In the list, `c` goes on to the callers of a caller.
---@see shoulderpeek.references
function M.callers()
	ask("textDocument/references", "Callers", as_text(), callers.from_references)
end

--- Lists the callers of a caller, one step further up. This is what `c` does in the list.
---@param item shoulderpeek.Item an entry of the list, with its `caller`
function M.callers_of(item)
	if not item.caller or item.caller.is_test then
		say(item.caller and "Nothing calls a test" or "This line is not inside a function")
		return
	end
	session.point_at(item.caller)
	M.callers()
end

--- Shows the test of this file, or the file of this test. Goes by the name (`user.rb`: `user_spec.rb`,
--- `user_test.rb`) and takes the closest folder. Opens at the test of the method under the cursor if there is one.
function M.spec()
	local win = session.source_win()
	local path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
	local found = spec.find(path)
	if #found == 0 then
		local _, is_test = spec.names(path)
		say(("No %s found for %s"):format(is_test and "file" or "test", vim.fs.basename(path)))
		return
	end
	local cursor = vim.api.nvim_win_get_cursor(win)
	local lines_of = buffers.reader()
	local method = callers.enclosing_in(path, lines_of(path), cursor[1], cursor[2])
	session.show(
		"Tests",
		vim.tbl_map(function(file)
			local lines = lines_of(file)
			local lnum = spec.line_about(lines, method and method.name)
			return { path = file, lnum = lnum, col = 0, text = vim.trim(lines[lnum] or "") }
		end, found)
	)
end

--- Opens the peek that was closed last, at the same place and with its history. Goes to the open one, if any.
function M.resume()
	session.resume()
end

--- Closes the peek from anywhere, also when the cursor is in another window.
function M.close()
	session.close()
end

--- Changes the defaults and defines the colors. Sets no keys outside of the window.
---
--- ```lua
--- require("shoulderpeek").setup({ border = "single", keys = { close = { "q", "<Esc>" } } })
--- ```
---@param options? shoulderpeek.Options what is left out keeps its default
function M.setup(options)
	config.setup(options)
	local function define_highlights()
		for name, link in pairs(HIGHLIGHTS) do
			vim.api.nvim_set_hl(0, name, { link = link, default = true })
		end
	end
	define_highlights()
	vim.api.nvim_create_autocmd("ColorScheme", {
		group = vim.api.nvim_create_augroup("shoulderpeek_highlights", { clear = true }),
		callback = define_highlights,
	})
end

return M
