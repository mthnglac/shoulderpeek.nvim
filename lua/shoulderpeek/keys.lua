-- The code window shows real buffers, which may be open in other windows too. The keys therefore exist only
-- while the cursor is in the peek window; a mapping the buffer already had comes back afterwards. So does
-- 'modifiable': a peek is for looking, but the same file stays editable in its other windows.
local M = {}

local held

local function each(maps, run)
	for _, map in ipairs(maps) do
		for _, lhs in ipairs(type(map.lhs) == "table" and map.lhs or { map.lhs or nil }) do
			for _, mode in ipairs(map.modes or { "n" }) do
				run(mode, lhs, map)
			end
		end
	end
end

function M.release()
	local previous = held
	held = nil
	if not previous or not vim.api.nvim_buf_is_valid(previous.buf) then
		return
	end
	vim.bo[previous.buf].modifiable = previous.modifiable
	each(previous.maps, function(mode, lhs)
		pcall(vim.api.nvim_buf_del_keymap, previous.buf, mode, lhs)
	end)
	vim.api.nvim_buf_call(previous.buf, function()
		for _, map in ipairs(previous.replaced) do
			vim.fn.mapset(map)
		end
	end)
end

function M.set(buf, maps)
	each(maps, function(mode, lhs, map)
		local options = { callback = map.run, desc = map.desc, nowait = true, silent = true, noremap = true }
		vim.api.nvim_buf_set_keymap(buf, mode, lhs, "", options)
	end)
end

function M.hold(buf, maps)
	if held and held.buf == buf then
		return
	end
	M.release()
	local replaced = {}
	vim.api.nvim_buf_call(buf, function()
		each(maps, function(mode, lhs)
			local map = vim.fn.maparg(lhs, mode, false, true)
			if map.buffer == 1 then
				replaced[#replaced + 1] = map
			end
		end)
	end)
	held = { buf = buf, maps = maps, replaced = replaced, modifiable = vim.bo[buf].modifiable }
	M.set(buf, maps)
	vim.bo[buf].modifiable = false
end

return M
