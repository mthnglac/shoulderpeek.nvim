local h = dofile("tests/helpers.lua")
local peek = require("shoulderpeek")

local FILES = {
	["lib/trip.lua"] = { "local M = {}", "function M.finish()", "  stop()", "end", "return M" },
	["spec/trip_spec.lua"] = { 'describe("start", function()', "end)", 'describe("finish", function()', "end)" },
	["lib/alone.lua"] = { "return 1" },
	["gems/activerecord-8.0.2/lib/base.lua"] = { "function save()", "end" },
}

describe("commands", function()
	local root, messages, notify

	before_each(function()
		h.reset()
		messages, notify = {}, vim.notify
		vim.notify = function(message)
			messages[#messages + 1] = message
		end
		peek.setup({})
		root = h.project(FILES)
		vim.cmd.edit(root .. "/lib/trip.lua")
		vim.api.nvim_win_set_cursor(0, { 3, 2 })
	end)

	after_each(function()
		h.reset()
		vim.notify = notify
	end)

	it("shows the test at the part about the method, and from there the file", function()
		vim.cmd("Shoulderpeek spec")
		assert.are.same({ "trip_spec.lua", 3, 0 }, h.here())
		vim.cmd("Shoulderpeek spec")
		assert.are.equal("trip.lua", h.here()[1])
		assert.are.equal(1, #h.floats())
	end)

	it("says so when there is no test, or no file for a test", function()
		vim.cmd.edit(root .. "/lib/alone.lua")
		peek.spec()
		vim.cmd.edit(root .. "/spec/gone_spec.lua")
		peek.spec()
		assert.are.same({ "No test found for alone.lua", "No file found for gone_spec.lua" }, messages)
		assert.are.equal(0, #h.floats())
	end)

	it("asks the server the right question for each command", function()
		local asked = {}
		local answers = {}
		for command, method in pairs({
			declaration = "textDocument/declaration",
			type_definition = "textDocument/typeDefinition",
			implementation = "textDocument/implementation",
		}) do
			answers[method] = function()
				asked[#asked + 1] = command
				return h.location(root .. "/lib/alone.lua", 1, 0, 6)
			end
		end
		h.serve(root, answers)
		for _, command in ipairs({ "declaration", "type_definition", "implementation" }) do
			vim.cmd("Shoulderpeek " .. command)
			h.wait_for_floats(1)
			assert.are.equal(command, asked[#asked])
			h.press("q")
		end
	end)

	it("names the library in the title", function()
		h.serve(root, {
			["textDocument/definition"] = h.location(root .. "/gems/activerecord-8.0.2/lib/base.lua", 1, 9, 4),
		})
		peek.definition()
		h.wait_for_floats(1)
		assert.truthy(h.title():find("base.lua:1 · activerecord 8.0.2", 1, true), h.title())
	end)

	it("keeps the peek, with its cursor, when a deeper question has no answer", function()
		local answer = h.location(root .. "/lib/alone.lua", 1, 0, 6)
		h.serve(root, {
			["textDocument/definition"] = function()
				return answer
			end,
		})
		peek.definition()
		h.wait_for_floats(1)
		answer = {}
		peek.definition()
		assert(vim.wait(1000, function()
			return #messages > 0
		end))
		assert.are.same({ "No definition found" }, messages)
		assert.are.same({ "alone.lua", 1, 0 }, h.here())
	end)

	it("does not look for callers of a test or outside of a function", function()
		peek.callers_of({ caller = { name = "it", lnum = 1, col = 0, is_test = true } })
		peek.callers_of({})
		assert.are.same({ "Nothing calls a test", "This line is not inside a function" }, messages)
	end)

	it("moves with the size of the screen", function()
		local columns = vim.o.columns
		peek.spec()
		local before = vim.api.nvim_win_get_width(0)
		vim.o.columns = columns + 40
		vim.api.nvim_exec_autocmds("VimResized", {})
		assert.is_true(vim.api.nvim_win_get_width(0) > before)
		assert.are.same({ "trip_spec.lua", 3, 0 }, h.here())
		vim.o.columns = columns
	end)

	it("copies the path relative to the current directory by default", function()
		vim.cmd.cd(root)
		peek.spec()
		h.press("Y")
		vim.cmd.cd("-")
		assert.are.equal("spec/trip_spec.lua:3", vim.fn.getreg('"'))
	end)
end)
