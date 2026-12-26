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

--- Shows where the symbol under the cursor is defined, in a window over your code. The line you are on stays
--- visible, and closing the window brings you back to it.
---
--- - One definition: its code is shown right away. Several: a list on the left, the code on the right.
--- - Called again inside the window, it goes on from there. The title shows the way, such as
---   `trip.rb › vehicle.rb › user.rb:42`; `<C-o>` leads back, `<C-i>` forward.
--- - The window shows the real file, read-only. `<CR>` opens it in place, `<C-v>` beside, `<C-x>` below,
---   `<C-t>` in a tab.
--- - Code of a library has its name and version in the title: `base.rb:42 · activerecord 8.0.2`.
---
--- Needs a language server that supports `textDocument/definition`; a message says so if there is none.
---
--- ```lua
--- vim.keymap.set("n", "<Space>gpd", require("shoulderpeek").definition, { desc = "Peek: definition" })
--- ```
---@see shoulderpeek.type_definition for the class of a variable
---@see shoulderpeek.references for the other direction
---@see shoulderpeek.resume to get a closed window back
function M.definition()
	ask("textDocument/definition", "Definitions", "No definition found")
end

--- Shows where the symbol under the cursor is declared.
---
--- Makes a difference in languages that keep the two apart, such as C with its header files: there this shows the
--- header, and `definition` the implementation. Many language servers do not support it; a message says so.
---@see shoulderpeek.definition
function M.declaration()
	ask("textDocument/declaration", "Declarations", "No declaration found")
end

--- Shows the type of the symbol under the cursor.
---
--- On a variable `definition` shows the line that sets it, this shows its class or interface:
---
--- ```ts
--- const order = await load(id) // definition: this line. type_definition: `interface Order`
--- ```
---
--- Needs a language server that supports `textDocument/typeDefinition`.
---@see shoulderpeek.definition
function M.type_definition()
	ask("textDocument/typeDefinition", "Type definitions", "No type definition found")
end

--- Shows the implementations of the interface, abstract class or method under the cursor.
---
--- Useful where `definition` only leads to a signature without a body, as in Go, TypeScript or Java. Several
--- implementations come as a list with the code beside it.
---
--- Needs a language server that supports `textDocument/implementation`.
---@see shoulderpeek.definition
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

--- Lists every use of the symbol under the cursor, grouped by file, with the code beside the list. The file you
--- came from is on top, and the definition itself is left out.
---
--- - Moving in the list changes the code. `<C-w>l` goes to the code, `<C-w>h` back to the list.
--- - When the language server finds no use, the name is searched as text in the Git repository. The list is then
---   called "Mentions", and can contain comments and other things with the same name.
---
--- The search exists because "unused" would often be wrong in dynamic languages. ruby-lsp, for example, finds no
--- use of a `module_function` when it is asked at the definition.
---@see shoulderpeek.callers for one entry per function instead of one per use
function M.references()
	ask("textDocument/references", "References", as_text())
end

--- Answers "who calls this?": lists the functions and tests that use the symbol under the cursor.
---
--- - One entry per function, however often it uses the symbol: `perform  3×`.
--- - Tests are named: `it "adds up the prices"`.
--- - `c` in the list shows the callers of the selected function, and so on up to the start. `<C-o>` leads back.
--- - Uses outside of a function, such as in a class body, are shown as the line they are on.
--- - Without any result the name is searched as text, as in `references`.
---
--- Built from the references of the language server and the Treesitter parser of the language, so it also works
--- with servers that have no call hierarchy. Without a parser it shows the lines instead of the functions.
---
--- ```lua
--- vim.keymap.set("n", "<Space>gpc", require("shoulderpeek").callers, { desc = "Peek: who calls it" })
--- ```
---@see shoulderpeek.references for every single use
function M.callers()
	ask("textDocument/references", "Callers", as_text(), callers.from_references)
end

--- Lists the callers of an entry of the list, one step further up. This is what `c` does in the list; there is
--- usually no reason to call it yourself.
---
--- Says so when the entry is a test, which nothing calls, or a line outside of a function.
---@param item shoulderpeek.Item an entry of the list, with its `caller`
---@see shoulderpeek.callers
function M.callers_of(item)
	if not item.caller or item.caller.is_test then
		say(item.caller and "Nothing calls a test" or "This line is not inside a function")
		return
	end
	session.point_at(item.caller)
	M.callers()
end

--- Shows the test of this file, or in a test the file it is about.
---
--- - Found by name, for `user.rb` for example `user_spec.rb`, `user_test.rb` and `test_user.rb`. `.test` and
---   `.spec` work too: `cart.test.ts`.
--- - `trips_spec.rb` also finds `trips_controller.rb`, and the other way round.
--- - Searched in the whole Git repository, ignored files left out. Of several matches the one in the most similar
---   folder comes first.
--- - Opens at the `describe` or `def test_…` of the method under the cursor, else at the top.
---
--- Needs no language server. A message says so when there is no test.
---
--- ```lua
--- vim.keymap.set("n", "<Space>gps", require("shoulderpeek").spec, { desc = "Peek: test of this file" })
--- ```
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

--- Opens the peek that was closed last: same file, same line, same list, and `<C-o>` still leads back through it.
---
--- For when you closed the window too early, or want to compare it with another place. Remembered until Nvim is
--- closed. When a peek is open already, the cursor goes there.
---@see shoulderpeek.close
function M.resume()
	session.resume()
end

--- Closes the peek, wherever the cursor is. Inside the window `q` does the same.
---
--- From inside, the cursor goes back to the line the peek was opened from. Files that were loaded only
--- to be looked at are unloaded again. Does nothing when no peek is open.
---@see shoulderpeek.resume to get it back
function M.close()
	session.close()
end

--- Changes the defaults and defines the colors. Everything is optional, and what you leave out keeps its default.
--- Sets no keys outside of the window: map `:Shoulderpeek …` or the functions yourself.
---
--- **Options**
--- - `width` = `0.8`, `height` = `0.6`: share of the screen. The height gives way to keep your line visible.
--- - `min_height` = `12`: lines.
--- - `list_width` = `0.35`: share of the window that the list gets.
--- - `border` = `"rounded"`, `zindex` = `45`: as in `nvim_open_win()`.
--- - `hints` = `true`: show the most important keys at the bottom of the window.
--- - `copy_path` = `"relative"`: what `Y` copies; `"absolute"` for the whole path.
--- - `keys`: keys inside the window. A string, a list of strings, or `false` for none.
---
--- **Keys**
--- - `close` = `"q"`, `back` = `"<C-o>"`, `forward` = `"<C-i>"`
--- - `open` = `"<CR>"`, `vsplit` = `"<C-v>"`, `split` = `"<C-x>"`, `tab` = `"<C-t>"`
--- - `copy` = `"Y"`, `focus_list` = `"<C-w>h"`, `focus_code` = `"<C-w>l"`, `callers` = `"c"`
---
--- ```lua
--- require("shoulderpeek").setup({
---   border = "single",
---   copy_path = "absolute",
---   keys = { close = { "q", "<Esc>" }, tab = false },
--- })
--- ```
---@param options? shoulderpeek.Options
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
