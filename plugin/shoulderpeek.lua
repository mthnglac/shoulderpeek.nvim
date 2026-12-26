local COMMANDS = {
	"definition",
	"declaration",
	"type_definition",
	"implementation",
	"references",
	"callers",
	"spec",
	"resume",
	"close",
}

vim.api.nvim_create_user_command("Shoulderpeek", function(command)
	if not vim.tbl_contains(COMMANDS, command.args) then
		vim.notify("Shoulderpeek: unknown command " .. command.args, vim.log.levels.ERROR)
		return
	end
	require("shoulderpeek")[command.args]()
end, {
	nargs = 1,
	desc = "Look at code without leaving your position",
	complete = function(typed)
		return vim.tbl_filter(function(name)
			return vim.startswith(name, typed)
		end, COMMANDS)
	end,
})
