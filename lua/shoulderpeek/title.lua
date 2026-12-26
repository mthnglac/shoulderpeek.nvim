local M = {}

local SEPARATOR = " › "

--- Name and version of the library a file belongs to, nil for code of the project.
function M.library(path)
	local gem, version = path:match(".*/gems/([^/]-)%-(%d[%w.]*)[/-]")
	if gem then
		return gem .. " " .. version
	end
	local checkout = path:match(".*/bundler/gems/([^/]+)%-%x+/")
	local ruby = path:match("/lib/ruby/(%d[%d.]*)/")
	local package = path:match(".*/node_modules/(@[^/]+/[^/]+)/") or path:match(".*/node_modules/([^/]+)/")
	return checkout or (ruby and "Ruby " .. ruby) or package or path:match(".*/site%-packages/([^/]+)/")
end

--- The way that led here: trip.rb › vehicle.rb › user.rb:42. The start gives way when it gets too long.
function M.trail(names, width)
	local first = 1
	local function text()
		return (first > 1 and "…" .. SEPARATOR or "") .. table.concat(names, SEPARATOR, first)
	end
	while first < #names and vim.fn.strdisplaywidth(text()) > width do
		first = first + 1
	end
	return text()
end

--- @return table[] chunks for the title of a window
function M.chunks(names, path, modified, width)
	local library = M.library(path)
	local extra = (library and vim.fn.strdisplaywidth(library) + 3 or 0) + (modified and 2 or 0)
	local chunks = { { " " .. M.trail(names, width - extra - 2) .. " ", "ShoulderpeekTitle" } }
	if library then
		chunks[#chunks + 1] = { "· " .. library .. " ", "ShoulderpeekLibrary" }
	end
	if modified then
		chunks[#chunks + 1] = { "● ", "ShoulderpeekModified" }
	end
	return chunks
end

return M
