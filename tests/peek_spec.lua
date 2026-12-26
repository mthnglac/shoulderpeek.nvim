local h = dofile("tests/helpers.lua")
local peek = require("shoulderpeek")

local FILES = {
	["trip.lua"] = { "local vehicle = require('vehicle')", "vehicle.start()", "-- end" },
	["vehicle.lua"] = { "local M = {}", "function M.start()", "  engine.run()", "end", "return M" },
	["engine.lua"] = { "function run()", "end" },
}

describe("peek", function()
	local root, messages, notify

	before_each(function()
		h.reset()
		messages, notify = {}, vim.notify
		vim.notify = function(message)
			messages[#messages + 1] = message
		end
		peek.setup({})
		root = h.project(FILES)
		vim.cmd.edit(root .. "/trip.lua")
		vim.api.nvim_win_set_cursor(0, { 2, 8 })
		h.serve(root, {
			["textDocument/definition"] = function(params)
				if params.textDocument.uri:find("trip.lua") then
					return h.location(root .. "/vehicle.lua", 2, 11, 5)
				end
				return { h.location(root .. "/engine.lua", 1, 9, 3) }
			end,
		})
	end)

	after_each(function()
		h.reset()
		vim.notify = notify
	end)

	local function definition()
		peek.definition()
		h.wait_for_floats(1)
	end

	local function deeper()
		vim.api.nvim_win_set_cursor(0, { 3, 9 })
		peek.definition()
		assert(vim.wait(1000, function()
			return h.here()[1] == "engine.lua"
		end))
	end

	it("shows the definition and returns to the same position", function()
		definition()
		assert.are.same({ "vehicle.lua", 2, 11 }, h.here())
		h.press("q")
		assert.are.same({ "trip.lua", 2, 8 }, h.here())
		assert.are.equal(0, #h.floats())
	end)

	it("goes deeper in the same window, shows the way, and back and forward", function()
		definition()
		local win = vim.api.nvim_get_current_win()
		deeper()
		assert.are.equal(win, vim.api.nvim_get_current_win())
		assert.are.equal(1, #h.floats())
		assert.truthy(h.title():find("trip.lua › vehicle.lua › engine.lua:1", 1, true))
		h.press("<C-o>")
		assert.are.same({ "vehicle.lua", 3, 9 }, h.here())
		h.press("<C-i>")
		assert.are.same({ "engine.lua", 1, 9 }, h.here())
	end)

	it("comes back with its history after it was closed", function()
		definition()
		deeper()
		h.press("q")
		peek.resume()
		assert.are.same({ "engine.lua", 1, 9 }, h.here())
		h.press("<C-o>")
		assert.are.same({ "vehicle.lua", 3, 9 }, h.here())
	end)

	it("leaves the line it was started from visible", function()
		for _, line in ipairs({ 1, 100, 200 }) do
			vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("x\n"):rep(199), "\n"))
			vim.api.nvim_win_set_cursor(0, { line, 0 })
			local row = vim.fn.screenpos(0, line, 1).row - 1
			local area = require("shoulderpeek.window").area(0)
			assert.is_true(row < area.row or row >= area.row + area.height, "line " .. line .. " is covered")
		end
	end)

	it("opens the file in the window, beside, below and in a tab", function()
		for key, windows in pairs({ ["<CR>"] = 1, ["<C-v>"] = 2, ["<C-x>"] = 2 }) do
			definition()
			h.press(key)
			assert.are.same({ "vehicle.lua", 2, 11 }, h.here())
			assert.are.equal(windows, #vim.api.nvim_tabpage_list_wins(0), key)
			assert.is_true(vim.bo.buflisted)
			vim.cmd("silent only")
			vim.cmd.edit(root .. "/trip.lua")
			vim.api.nvim_win_set_cursor(0, { 2, 8 })
		end
		definition()
		h.press("<C-t>")
		assert.are.same({ "vehicle.lua", 2, 11 }, h.here())
		assert.are.equal(2, #vim.api.nvim_list_tabpages())
	end)

	it("leads back with Ctrl-O after opening a file", function()
		definition()
		h.press("<CR>")
		vim.cmd("normal! " .. vim.keycode("<C-o>"))
		assert.are.same({ "trip.lua", 2, 8 }, h.here())
	end)

	it("keeps its way back apart from the one of the window it was opened from", function()
		vim.cmd("normal! gg")
		vim.cmd("normal! G")
		vim.api.nvim_win_set_cursor(0, { 2, 8 })
		local before = vim.fn.getjumplist()
		for _, close in ipairs({ "q", "<C-w>c" }) do
			definition()
			vim.cmd("normal! G")
			vim.cmd("normal! gg")
			vim.api.nvim_win_set_cursor(0, { 3, 9 })
			deeper()
			h.press("<C-o>")
			h.press("<C-i>")
			h.press("<C-o>")
			h.press("<C-o>") -- at the start: stays there instead of leaving the peek
			assert.are.equal("vehicle.lua", h.here()[1])
			h.press(close)
			vim.wait(50, function()
				return #h.floats() == 0
			end)
			assert.are.same(before, vim.fn.getjumplist())
		end
	end)

	it("does not pass its window options on to the file it opens", function()
		vim.wo.number, vim.wo.foldenable = false, true
		definition()
		h.press("<CR>")
		assert.are.same({ false, true, "" }, { vim.wo.number, vim.wo.foldenable, vim.wo.winhighlight })
	end)

	it("does not leave its window options behind for files that are open anyway", function()
		vim.wo.number = false
		vim.cmd.edit(root .. "/vehicle.lua")
		vim.cmd.edit(root .. "/trip.lua")
		for _, close in ipairs({ "q", "<C-w>c" }) do
			definition()
			h.press(close)
			vim.wait(50, function()
				return false
			end)
			vim.cmd.split()
			vim.cmd.buffer("vehicle.lua")
			assert.are.same({ false, "" }, { vim.wo.number, vim.wo.winhighlight }, close)
			vim.cmd.close()
		end
	end)

	it("keeps its keys to its own window, also when the file is open elsewhere", function()
		vim.cmd.vsplit(root .. "/vehicle.lua")
		vim.keymap.set("n", "q", "<Cmd>let g:own_q = 1<CR>", { buffer = 0 })
		vim.cmd.wincmd("p")
		definition()
		assert.truthy(vim.fn.maparg("q", "n", false, true).desc:find("Peek"))
		vim.api.nvim_set_current_win(vim.fn.bufwinid(root .. "/vehicle.lua"))
		assert.are.equal("<Cmd>let g:own_q = 1<CR>", vim.fn.maparg("q", "n"))
		assert.are.equal("", vim.fn.maparg("<C-t>", "n"))
	end)

	it("is read-only, but only in its own window", function()
		vim.cmd.vsplit(root .. "/vehicle.lua")
		local beside = vim.api.nvim_get_current_win()
		vim.cmd.wincmd("p")
		definition()
		assert.is_false(vim.bo.modifiable)
		assert.has_error(function()
			vim.cmd("normal! dd")
		end)
		vim.api.nvim_set_current_win(beside)
		assert.is_true(vim.bo.modifiable)
	end)

	it("leaves the files editable when it closes, goes on or opens them", function()
		definition()
		local vehicle = vim.api.nvim_get_current_buf()
		deeper()
		assert.is_true(vim.bo[vehicle].modifiable)
		assert.is_false(vim.bo.modifiable)
		h.press("<C-v>")
		assert.is_true(vim.bo.modifiable)
	end)

	it("does not unlock a file that was locked before", function()
		vim.cmd.vsplit(root .. "/vehicle.lua")
		vim.bo.modifiable = false
		vim.cmd.wincmd("p")
		definition()
		h.press("q")
		assert.is_false(vim.bo[vim.fn.bufnr(root .. "/vehicle.lua")].modifiable)
	end)

	it("does not start a rename that would stop halfway", function()
		definition()
		h.press("grn")
		assert.truthy(messages[1]:find("read-only, <C-v>", 1, true))
	end)

	it("shows that the file has unsaved changes", function()
		vim.cmd.vsplit(root .. "/vehicle.lua")
		vim.bo.modified = true
		vim.cmd.wincmd("p")
		definition()
		assert.truthy(h.title():find("●"))
	end)

	it("removes files that were only looked at", function()
		definition()
		h.press("q")
		assert.are.equal(-1, vim.fn.bufnr(root .. "/vehicle.lua"))
	end)

	it("copies the path with the line, or the selected lines", function()
		peek.setup({ copy_path = "absolute" })
		definition()
		h.press("Y")
		assert.are.equal(root .. "/vehicle.lua:2", vim.fn.getreg('"'))
		h.press("VjY")
		assert.are.equal(root .. "/vehicle.lua:2-3", vim.fn.getreg('"'))
	end)

	it("closes completely when its window is closed another way", function()
		definition()
		vim.cmd("close")
		vim.wait(200, function()
			return false
		end)
		assert.are.equal("trip.lua", h.here()[1])
		definition()
		assert.are.equal("vehicle.lua", h.here()[1])
	end)

	it("says so when no server can answer", function()
		peek.implementation()
		assert.truthy(messages[1]:find("textDocument/implementation", 1, true))
	end)

	it("has a command that completes", function()
		assert.are.same({ "definition", "declaration" }, vim.fn.getcompletion("Shoulderpeek de", "cmdline"))
	end)
end)
