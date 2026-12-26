-- The open peek: one window, a list beside it when there are several results, and the way that led here.
local buffers = require("shoulderpeek.buffers")
local config = require("shoulderpeek.config")
local history = require("shoulderpeek.history")
local keys = require("shoulderpeek.keys")
local list = require("shoulderpeek.list")
local title = require("shoulderpeek.title")
local window = require("shoulderpeek.window")

local M = {}

local GROUP = vim.api.nvim_create_augroup("shoulderpeek", { clear = true })

local state -- nil while nothing is open
local last -- the history of the peek closed last

local function valid(win)
	return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function current()
	return history.current(state.history)
end

local function current_item()
	local entry = current()
	return entry.items[entry.selected]
end

--- Changes the open peek without closing it over the windows that go away on purpose.
local function rearrange(change)
	state.busy = true
	local ok, err = pcall(change)
	if state then
		state.busy = false
	end
	if not ok then
		error(err, 0)
	end
end

-- What is on the screen ---------------------------------------------------------------------------------

local function hint()
	local names = config.options.keys
	local parts = {}
	local function add(key, text)
		if key then
			parts[#parts + 1] = (type(key) == "table" and key[1] or key) .. " " .. text
		end
	end
	add(names.open, "open")
	add(names.vsplit, "beside")
	add(names.back, "back")
	add(names.copy, "copy path")
	add(names.close, "close")
	return " " .. table.concat(parts, " · ") .. " "
end

local function draw_title()
	if not state or not valid(state.code_win) then
		return
	end
	local names = { state.origin_name }
	for index = 1, state.history.index do
		local entry = state.history.entries[index]
		names[#names + 1] = vim.fs.basename(entry.items[entry.selected].path)
	end
	local item = current_item()
	names[#names] = names[#names] .. ":" .. item.lnum
	local width = vim.api.nvim_win_get_width(state.code_win)
	local modified = vim.bo[vim.api.nvim_win_get_buf(state.code_win)].modified
	local placement = { title = title.chunks(names, item.path, modified, width), title_pos = "left" }
	if config.options.hints and config.options.border ~= "none" then
		local text = hint()
		placement.footer = vim.fn.strdisplaywidth(text) <= width and { { text, "ShoulderpeekHint" } } or ""
		placement.footer_pos = "right"
	end
	vim.api.nvim_win_set_config(state.code_win, placement)
end

local function draw_code()
	local entry, item = current(), current_item()
	local buf = buffers.load(item.path)
	if state.unchanged[buf] == nil then
		state.unchanged[buf] = not vim.bo[buf].modified
	end
	local placement = window.split(state.area, #entry.items > 1)
	local new = not valid(state.code_win)
	if not new then
		window.unstyle(state.code_win, state.origin_options)
	end
	state.code_win = window.place(state.code_win, buf, new, placement)
	window.style_code(state.code_win)
	local last_line = vim.api.nvim_buf_line_count(buf)
	local cursor = entry.cursor or { item.lnum, item.col }
	pcall(vim.api.nvim_win_set_cursor, state.code_win, { math.min(cursor[1], last_line), cursor[2] })
	vim.api.nvim_win_call(state.code_win, function()
		vim.cmd("normal! zz")
		vim.fn.clearmatches()
		if item.end_col and item.end_col > item.col then
			vim.fn.matchaddpos("ShoulderpeekMatch", { { item.lnum, item.col + 1, item.end_col - item.col } })
		end
	end)
	draw_title()
end

local function draw_list()
	local entry = current()
	if #entry.items < 2 then
		if valid(state.list_win) then
			vim.api.nvim_win_close(state.list_win, true)
		end
		state.list_win = nil
		return
	end
	state.view = list.render(entry.items)
	list.draw(state.list_buf, state.view)
	local _, placement = window.split(state.area, true)
	placement.title = (" %s (%d) "):format(entry.title, #entry.items)
	state.list_win = window.place(state.list_win, state.list_buf, false, placement)
	window.style_list(state.list_win)
	state.list_line = state.view.line_of[entry.selected]
	vim.api.nvim_win_set_cursor(state.list_win, { state.list_line, 0 })
end

local function draw()
	rearrange(function()
		draw_code()
		draw_list()
		local entry = current()
		local focus_list = valid(state.list_win) and entry.focus ~= "code"
		vim.api.nvim_set_current_win(focus_list and state.list_win or state.code_win)
	end)
	M.sync_keys()
end

-- Moving around -----------------------------------------------------------------------------------------

--- Shows the item the cursor of the list is on.
local function select_item()
	if not state or not valid(state.list_win) or vim.api.nvim_get_current_win() ~= state.list_win then
		return
	end
	local line = vim.api.nvim_win_get_cursor(state.list_win)[1]
	local on_item = list.nearest_item_line(state.view, line, state.list_line)
	if on_item ~= line then
		vim.api.nvim_win_set_cursor(state.list_win, { on_item, 0 })
	end
	state.list_line = on_item
	local index = state.view.item_at[on_item]
	if index ~= current().selected then
		state.history = history.update(state.history, { selected = index, cursor = false })
		rearrange(draw_code)
	end
end

--- Remembers where the cursor is, for the way back.
local function remember()
	select_item()
	local in_list = vim.api.nvim_get_current_win() == state.list_win
	state.history = history.update(state.history, {
		cursor = vim.api.nvim_win_get_cursor(state.code_win),
		focus = in_list and "list" or "code",
	})
end

local function travel(step)
	return function()
		local moved = history.move(state.history, step)
		if not moved then
			return
		end
		remember()
		-- `remember` made a new history, so move again from there.
		state.history = history.move(state.history, step)
		draw()
	end
end

-- Leaving -----------------------------------------------------------------------------------------------

local function names_of_unsaved()
	local names = {}
	for buf, was_unchanged in pairs(state.unchanged) do
		if was_unchanged and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
			names[#names + 1] = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":.")
		end
	end
	table.sort(names)
	return names
end

--- @param keep_files boolean|nil the caller still needs the buffers
function M.close(keep_files)
	if not state then
		return
	end
	local closing, unsaved = state, names_of_unsaved()
	if valid(state.code_win) then
		remember()
		window.unstyle(state.code_win, state.origin_options)
	end
	last = { history = state.history }
	vim.api.nvim_clear_autocmds({ group = GROUP })
	keys.release()
	state = nil
	local inside = vim.tbl_contains({ closing.code_win, closing.list_win }, vim.api.nvim_get_current_win())
	for _, win in ipairs({ closing.list_win or -1, closing.code_win or -1 }) do
		if valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end
	if inside and valid(closing.origin_win) then
		vim.api.nvim_set_current_win(closing.origin_win)
	end
	pcall(vim.api.nvim_buf_delete, closing.list_buf, { force = true })
	if not keep_files then
		buffers.clean_up()
	end
	if #unsaved > 0 then
		local message = "Changed in the peek but not saved: " .. table.concat(unsaved, ", ")
		vim.notify(message, vim.log.levels.WARN, { title = "shoulderpeek" })
	end
end

--- @param command string|nil what makes the window for the file: "vsplit", "split", "tab split"
local function open_in(command)
	return function()
		select_item()
		local buf, cursor = vim.api.nvim_win_get_buf(state.code_win), vim.api.nvim_win_get_cursor(state.code_win)
		M.close(true)
		vim.cmd("normal! m'") -- so Ctrl-O leads back
		if command then
			vim.cmd(command)
		end
		vim.bo[buf].buflisted = true
		vim.api.nvim_win_set_buf(0, buf)
		vim.api.nvim_win_set_cursor(0, cursor)
		vim.cmd("normal! zz")
		buffers.clean_up()
	end
end

local function copy_path()
	select_item()
	local path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(state.code_win))
	if config.options.copy_path == "relative" then
		path = vim.fn.fnamemodify(path, ":.")
	end
	local first = vim.api.nvim_win_get_cursor(state.code_win)[1]
	local text = ("%s:%d"):format(path, first)
	if vim.api.nvim_get_mode().mode:find("^[vV\22]") then
		local from, to = vim.fn.line("v"), vim.fn.line(".")
		text = ("%s:%d-%d"):format(path, math.min(from, to), math.max(from, to))
		vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
	end
	vim.fn.setreg("+", text)
	vim.fn.setreg('"', text)
	vim.notify("Copied " .. text, vim.log.levels.INFO, { title = "shoulderpeek" })
end

-- Keys and events ---------------------------------------------------------------------------------------

local function focus(name)
	return function()
		if valid(state[name]) then
			select_item()
			vim.api.nvim_set_current_win(state[name])
		end
	end
end

local function callers_of_selected()
	select_item()
	require("shoulderpeek").callers_of(current_item())
end

local function maps()
	local names = config.options.keys
	return {
		{ lhs = names.close, run = M.close, desc = "Peek: close" },
		{ lhs = names.back, run = travel(-1), desc = "Peek: back" },
		{ lhs = names.forward, run = travel(1), desc = "Peek: forward" },
		{ lhs = names.open, run = open_in(), desc = "Peek: open here" },
		{ lhs = names.vsplit, run = open_in("vsplit"), desc = "Peek: open beside" },
		{ lhs = names.split, run = open_in("split"), desc = "Peek: open below" },
		{ lhs = names.tab, run = open_in("tab split"), desc = "Peek: open in a tab" },
		{ lhs = names.copy, run = copy_path, modes = { "n", "x" }, desc = "Peek: copy path and line" },
		{ lhs = names.focus_list, run = focus("list_win"), desc = "Peek: go to the list" },
		{ lhs = names.focus_code, run = focus("code_win"), desc = "Peek: go to the code" },
	}
end

--- The keys follow the cursor: in the code window they are set, anywhere else they are not.
function M.sync_keys()
	if state and vim.api.nvim_get_current_win() == state.code_win then
		keys.hold(vim.api.nvim_win_get_buf(state.code_win), maps())
	else
		keys.release()
	end
end

local function watch()
	local function on(events, callback, options)
		local settings = vim.tbl_extend("force", { group = GROUP, callback = callback }, options or {})
		vim.api.nvim_create_autocmd(events, settings)
	end
	on({ "WinEnter", "BufEnter" }, function()
		if not state.busy then
			M.sync_keys()
		end
	end)
	on({ "TextChanged", "InsertLeave", "BufWritePost" }, draw_title) -- for the sign of unsaved changes
	on("CursorMoved", select_item, { buffer = state.list_buf })
	on("WinClosed", function(event)
		local win = tonumber(event.match)
		if not state.busy and (win == state.code_win or win == state.list_win) then
			window.unstyle(state.code_win, state.origin_options)
			vim.schedule(function()
				M.close()
			end)
		end
	end)
	on("VimResized", function()
		if valid(state.origin_win) and vim.api.nvim_get_current_tabpage() == state.tab then
			state.area = window.area(state.origin_win)
			remember()
			draw()
		end
	end)
end

local function start(places)
	M.close()
	local origin_win = vim.api.nvim_get_current_win()
	local list_buf = vim.api.nvim_create_buf(false, true)
	-- Without a name, a tabline or statusline shows "[No Name]" while the cursor is in the list.
	vim.api.nvim_buf_set_name(list_buf, ("shoulderpeek://%d/results"):format(list_buf))
	local origin_path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(origin_win))
	state = {
		history = places,
		origin_win = origin_win,
		origin_options = window.options_of(origin_win),
		origin_name = origin_path == "" and "[No Name]" or vim.fs.basename(origin_path),
		tab = vim.api.nvim_get_current_tabpage(),
		area = window.area(origin_win),
		list_buf = list_buf,
		unchanged = {}, -- by buffer: whether it had no unsaved changes when the peek first showed it
	}
	vim.bo[list_buf].filetype = "shoulderpeek"
	keys.set(
		list_buf,
		vim.list_extend(maps(), {
			{ lhs = config.options.keys.callers, run = callers_of_selected, desc = "Peek: who calls this one" },
		})
	)
	watch()
	draw()
end

-- For the rest of the plugin ----------------------------------------------------------------------------

--- The window whose cursor a question is about.
function M.source_win()
	local win = vim.api.nvim_get_current_win()
	if state and win == state.list_win then
		select_item()
		return state.code_win
	end
	return win
end

--- Puts the cursor of the code window on a position to ask about it; the way back leads to where it was.
function M.point_at(position)
	remember()
	state.pointed = true
	vim.api.nvim_win_set_cursor(state.code_win, { position.lnum, position.col })
end

--- Undoes `point_at`, when the question had no answer.
function M.stay()
	if state and state.pointed then
		state.pointed = false
		vim.api.nvim_win_set_cursor(state.code_win, current().cursor)
	end
end

--- Shows results: in the open peek when it has the cursor, else in a new one.
--- @param name string title of the list
function M.show(name, items)
	local win = vim.api.nvim_get_current_win()
	local inside = state and (win == state.code_win or win == state.list_win)
	local path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(inside and state.code_win or win))
	local entry = { title = name, items = list.sort(items, path), selected = 1 }
	if inside then
		if not state.pointed then
			remember()
		end
		state.pointed = false
		state.history = history.push(state.history, entry)
		draw()
	else
		start(history.push(history.new(), entry))
	end
end

--- Opens the peek that was closed last, with its history.
function M.resume()
	if state then
		vim.api.nvim_set_current_win(state.code_win)
	elseif last then
		start(last.history)
	else
		vim.notify("Nothing to go back to yet", vim.log.levels.INFO, { title = "shoulderpeek" })
	end
end

return M
