-- Finds the test of a file, or the file of a test, by name.
local M = {}

-- { pattern of a test's name without extension, how a test of `name` is called }
local FORMS = {
	{ "^(.+)_spec$", "%s_spec" },
	{ "^(.+)_test$", "%s_test" },
	{ "^test_(.+)$", "test_%s" },
	{ "^(.+)%.test$", "%s.test" },
	{ "^(.+)%.spec$", "%s.spec" },
}

--- The names the counterpart of a file can have.
---@return string[] names, boolean is_test
function M.names(path)
	local base = vim.fs.basename(path)
	local stem, extension = base:match("^(.+)(%.[^.]+)$")
	if not stem then
		return {}, false
	end
	for _, form in ipairs(FORMS) do
		local name = stem:match(form[1])
		if name then
			-- A request spec is called after the resource: trips_spec.rb tests trips_controller.rb.
			return { name .. extension, name .. "_controller" .. extension }, true
		end
	end
	local stems = { stem, stem:match("^(.+)_controller$") }
	local names = {}
	for _, name in ipairs(stems) do
		for _, form in ipairs(FORMS) do
			names[#names + 1] = form[2]:format(name) .. extension
		end
	end
	return names, false
end

--- The more folders two paths share, and the fewer the other one has besides, the closer they are.
local function closeness(path, other)
	local folders = {}
	for folder in vim.fs.dirname(path):gmatch("[^/]+") do
		folders[folder] = true
	end
	local shared = 0
	for folder in vim.fs.dirname(other):gmatch("[^/]+") do
		shared = shared + (folders[folder] and 1 or -1)
	end
	return shared
end

---@return string[] paths, the best match first
function M.find(path)
	local root = vim.fs.root(path, ".git")
	local names, is_test = M.names(path)
	if not root or #names == 0 then
		return {}
	end
	local command = { "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--" }
	for _, name in ipairs(names) do
		command[#command + 1] = ":(glob)**/" .. name
	end
	local result = vim.system(command, { cwd = root }):wait()
	if result.code ~= 0 then
		return {}
	end
	local found, exact = {}, false
	for relative in result.stdout:gmatch("[^%z]+") do
		local file = root .. "/" .. relative
		if file ~= path and vim.uv.fs_stat(file) then
			found[#found + 1] = file
			exact = exact or vim.fs.basename(file) == names[1]
		end
	end
	if is_test and exact then -- trip_spec.rb belongs to trip.rb, not to trip_controller.rb
		found = vim.tbl_filter(function(file)
			return vim.fs.basename(file) == names[1]
		end, found)
	end
	table.sort(found, function(a, b)
		local close_a, close_b = closeness(path, a), closeness(path, b)
		return close_a == close_b and a < b or close_a > close_b
	end)
	return found
end

--- The line of a test about a method: `describe "#finish"`, `def test_finish`, `it("finish")`.
function M.line_about(lines, name)
	name = name and name:match("[^.:]+$") -- `M.finish` is tested as "finish"
	if name then
		local quoted = "%f[%w_]" .. vim.pesc(name) .. "%f[^%w_?!]"
		for number, line in ipairs(lines) do
			if line:find("^%s*[%w_.]*describe.*" .. quoted) or line:find("def test_" .. vim.pesc(name), 1) then
				return number
			end
		end
	end
	return 1
end

return M
