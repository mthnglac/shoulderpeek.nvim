local h = dofile("tests/helpers.lua")
local peek = require("shoulderpeek")

local FILES = {
	["b.lua"] = { "function finish()", "end", "", "function trip()", "  finish()", "  finish()", "end" },
	["a.lua"] = { "function report()", "  finish()", "end", "finish()" },
	["c.lua"] = { "function main()", "  trip()", "end" },
}

describe("callers", function()
	it("names the test a call is in", function()
		local lines = { 'it("finishes", function()', "  finish()", "end)" }
		local found = require("shoulderpeek.callers").enclosing_in("/x/a_spec.lua", lines, 2, 2)
		assert.are.same({ 1, true }, { found.lnum, found.is_test })
		assert.truthy(vim.startswith(found.name, 'it("finishes"'))
	end)
end)

describe("list", function()
	local root, server_finds_nothing

	before_each(function()
		h.reset()
		server_finds_nothing = false
		peek.setup({})
		root = h.project(FILES)
		vim.cmd.edit(root .. "/b.lua")
		vim.api.nvim_win_set_cursor(0, { 1, 9 })
		h.serve(root, {
			["textDocument/references"] = function(params)
				if server_finds_nothing then
					return {}
				end
				if params.position.line == 3 then
					return { h.location(root .. "/c.lua", 2, 2, 4), h.location(root .. "/a.lua", 4, 0, 6) }
				end
				return {
					h.location(root .. "/a.lua", 4, 0, 6),
					h.location(root .. "/a.lua", 2, 2, 6),
					h.location(root .. "/b.lua", 5, 2, 6),
					h.location(root .. "/b.lua", 6, 2, 6),
				}
			end,
		})
	end)

	after_each(h.reset)

	local function code()
		for _, win in ipairs(h.floats()) do
			if vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "shoulderpeek" then
				return vim.api.nvim_win_call(win, h.here)
			end
		end
	end

	local function move(keys)
		h.press(keys)
		vim.api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
	end

	it("groups references by file, the current file first, and follows the cursor", function()
		peek.references()
		h.wait_for_floats(2)
		assert.are.equal("shoulderpeek", vim.bo.filetype)
		local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
		assert.are.equal(6, #lines)
		assert.truthy(lines[1]:find("b.lua", 1, true) and lines[4]:find("a.lua", 1, true))
		assert.are.same({ "b.lua", 5, 2 }, code())
		move("j")
		assert.are.same({ "b.lua", 6, 2 }, code())
		move("j")
		assert.are.same({ "a.lua", 2, 2 }, code())
		move("k")
		assert.are.same({ "b.lua", 6, 2 }, code())
		move("gg")
		assert.are.same({ "b.lua", 5, 2 }, code())
	end)

	it("switches between list and code, and opens the selected result", function()
		peek.references()
		h.wait_for_floats(2)
		h.press("<C-w>l")
		assert.are.same({ "b.lua", 5, 2 }, h.here())
		h.press("<C-w>h")
		assert.are.equal("shoulderpeek", vim.bo.filetype)
		move("G")
		h.press("<CR>")
		assert.are.same({ "a.lua", 4, 0 }, h.here())
		assert.are.equal(0, #h.floats())
	end)

	it("lists each caller once, and their callers with c", function()
		peek.callers()
		h.wait_for_floats(2)
		local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
		assert.truthy(text:find("trip  2×", 1, true), text)
		assert.truthy(text:find("report", 1, true))
		h.press("c")
		assert(vim.wait(1000, function()
			return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false)):find("main") ~= nil
		end))
		h.press("<C-o>")
		assert.truthy(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false)):find("trip"))
		assert.are.same({ "b.lua", 5, 2 }, code())
	end)

	it("gives the list a name for tablines and statuslines", function()
		peek.references()
		h.wait_for_floats(2)
		assert.equals("results", vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t"))
	end)

	it("looks for the name as text when the server finds no use", function()
		server_finds_nothing = true
		peek.callers()
		h.wait_for_floats(2)
		local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
		assert.truthy(text:find("trip  2×", 1, true), text)
		assert.truthy(text:find("report", 1, true), text)
		assert.is_nil(text:find("    1  finish", 1, true), text) -- the definition itself
		assert.truthy(h.title():find("Mentions of finish", 1, true), h.title())
	end)

	it("stays on the selected result when nobody calls it", function()
		vim.cmd.edit(root .. "/c.lua") -- nothing contains the name "main" but its definition
		vim.api.nvim_win_set_cursor(0, { 2, 2 })
		local lonely = { path = root .. "/c.lua", lnum = 2, col = 2, end_col = 6, text = "trip()" }
		lonely.caller = { name = "main", lnum = 1, col = 9, is_test = false }
		require("shoulderpeek.session").show("Callers", { lonely })
		server_finds_nothing = true
		local said
		local notify = vim.notify
		vim.notify = function(message)
			said = message
		end
		peek.callers_of(lonely)
		vim.wait(1000, function()
			return said ~= nil
		end)
		vim.notify = notify
		assert.are.equal("No use found, and main appears nowhere else", said)
		assert.are.same({ "c.lua", 2, 2 }, h.here())
	end)

	it("returns from a deeper look to the list, on the same item", function()
		peek.references()
		h.wait_for_floats(2)
		move("j")
		h.press("<C-w>l")
		vim.api.nvim_win_set_cursor(0, { 4, 9 })
		peek.references()
		assert(vim.wait(1000, function()
			return code()[1] == "a.lua"
		end))
		h.press("<C-o>")
		assert.are.same({ "b.lua", 4, 9 }, h.here())
		assert.are.equal(2, #h.floats())
	end)
end)
