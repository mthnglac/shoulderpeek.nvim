-- Finds the function each reference is in. Not every language server knows the callers of a function
-- (ruby-lsp does not), but references and Treesitter are enough to tell.
local buffers = require("shoulderpeek.buffers")

local M = {}

local FUNCTION_VALUES = { arrow_function = true, function_expression = true, ["function"] = true }

---@return TSNode|nil the node with the name, when `node` defines a function
local function name_of_function(node)
	local kind = node:type()
	local name = node:field("name")[1]
	if not name then
		return nil
	end
	if kind == "variable_declarator" then -- const run = () => { ... }
		local value = node:field("value")[1]
		return value and FUNCTION_VALUES[value:type()] and name or nil
	end
	local defines = kind:find("method") or kind:find("function")
	return defines and not kind:find("call") and not kind:find("invocation") and name or nil
end

-- What test frameworks call a single test, which is a call with a block and not a function.
local TESTS = { it = true, test = true, specify = true, example = true, scenario = true }

---@return boolean whether `node` is a test such as `it "finishes" do ... end`
local function is_test(node, source)
	local called = node:field("method")[1] or node:field("function")[1] or node:field("name")[1]
	return called ~= nil and node:type():find("call") ~= nil and TESTS[vim.treesitter.get_node_text(called, source)]
		or false
end

---@return TSNode|nil root
local function parse(path, lines)
	local filetype = vim.filetype.match({ filename = path, contents = lines })
	local language = filetype and vim.treesitter.language.get_lang(filetype)
	if not language or not vim.treesitter.language.add(language) then
		return nil
	end
	return vim.treesitter.get_string_parser(table.concat(lines, "\n"), language):parse()[1]:root()
end

--- The function or test around a position. A test has no name that something else could refer to.
---@return shoulderpeek.Caller?
function M.enclosing(root, lines, lnum, col)
	local node = root:named_descendant_for_range(lnum - 1, col, lnum - 1, col)
	local source = table.concat(lines, "\n")
	while node do
		local name = name_of_function(node)
		if name then
			local row, start = name:range()
			return {
				name = vim.treesitter.get_node_text(name, source),
				lnum = row + 1,
				col = start,
			}
		end
		if is_test(node, source) then
			local row, start = node:range()
			local text = vim.trim(lines[row + 1]):gsub("%s+do$", ""):gsub("%s*{$", "")
			return { name = text, lnum = row + 1, col = start, is_test = true }
		end
		node = node:parent()
	end
	return nil
end

--- Same for a file that is not parsed yet.
function M.enclosing_in(path, lines, lnum, col)
	local ok, root = pcall(parse, path, lines)
	return ok and root and M.enclosing(root, lines, lnum, col) or nil
end

--- One item per calling function instead of one per reference. Code outside a function stays as it is.
---@param references shoulderpeek.Item[]
---@return shoulderpeek.Item[]
function M.from_references(references)
	local lines_of, roots, callers, by_key = buffers.reader(), {}, {}, {}
	for _, reference in ipairs(references) do
		local path, lines = reference.path, lines_of(reference.path)
		if roots[path] == nil then
			local ok, root = pcall(parse, path, lines)
			roots[path] = ok and root or false
		end
		local caller = roots[path] and M.enclosing(roots[path], lines, reference.lnum, reference.col)
		local is_definition = caller and caller.lnum == reference.lnum and caller.col == reference.col
		local key = caller and ("%s:%d:%d"):format(path, caller.lnum, caller.col)
		if caller and by_key[key] then
			local index = by_key[key]
			callers[index] = vim.tbl_extend("force", callers[index], { count = callers[index].count + 1 })
		elseif not is_definition then
			callers[#callers + 1] =
				vim.tbl_extend("force", reference, { label = caller and caller.name, caller = caller, count = 1 })
			if key then
				by_key[key] = #callers
			end
		end
	end
	return callers
end

return M
