<div align="center">

<img src="assets/icon.svg" width="140" alt="">

# shoulderpeek.nvim

Peek at definitions, references, callers and tests in one floating window,<br>without losing your place in Neovim.

[![CI](https://github.com/mthnglac/shoulderpeek.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/mthnglac/shoulderpeek.nvim/actions/workflows/ci.yml) [![Neovim 0.13+](https://img.shields.io/badge/Neovim-0.13%2B-57A143?logo=neovim&logoColor=white)](https://neovim.io) [![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

Named after the shoulder peek in shooters: step out for a moment, get the information, step back.

**Who calls `total`?** The methods and the tests, with their code beside them:

![A list of the callers of a method, grouped by file, with the code of the selected one beside it](assets/callers.png)

**From definition to definition**, with the way back in the title:

![A floating window below the source line, titled checkout.rb › order.rb › customer.rb:15](assets/trail.png)

## Features

- **One window with a history.** Go from definition to definition in the same window, back with `<C-o>`,
  forward with `<C-i>`. The title shows the way: `trip.rb › vehicle.rb › user.rb:42`.
- **References beside the code.** Several results come as a list, grouped by file; the code follows the cursor.
- **Who calls it?** The calling functions and tests instead of every single reference, and `c` for their
  callers. Works with every language server that knows references and every language with a Treesitter parser.
- **Never a wrong "unused".** When the language server finds no use, the name is searched as text, and the list
  is called "Mentions" instead.
- **The test of a file**, at the method under the cursor, and the file of a test.
- **Real files, read-only.** With highlighting, LSP and git signs. To change something, `<C-v>` opens the file
  beside your code. `●` in the title: the file has unsaved changes.
- **Libraries are named**: `base.rb:42 · activerecord 8.0.2`.
- The line you started from stays visible.

## Installation

Needs Neovim 0.13 or later, and a language server for definitions. With lazy.nvim:

```lua
{
	"mthnglac/shoulderpeek.nvim",
	cmd = "Shoulderpeek",
	opts = {},
	keys = {
		{ "<Space>gpd", "<Cmd>Shoulderpeek definition<CR>" },
		{ "<Space>gpr", "<Cmd>Shoulderpeek references<CR>" },
		{ "<Space>gpc", "<Cmd>Shoulderpeek callers<CR>" },
		{ "<Space>gps", "<Cmd>Shoulderpeek spec<CR>" },
		{ "<Space>gpp", "<Cmd>Shoulderpeek resume<CR>" },
	},
}
```

The plugin sets no global keys itself.

## Commands

Each is also a function: `require("shoulderpeek").definition()`.

| `:Shoulderpeek …` | Shows |
|---|---|
| `definition`, `declaration`, `type_definition`, `implementation` | where the symbol under the cursor comes from |
| `references` | where it is used |
| `callers` | the functions and tests that use it |
| `spec` | the test of this file, or the file of this test |
| `resume` | the peek closed last, with its history |
| `close` | |

Used inside the window they go on from there.

## Keys in the window

| Key | |
|---|---|
| `q` | close |
| `<C-o>` / `<C-i>` | back / forward |
| `<CR>` | open the file here |
| `<C-v>` / `<C-x>` / `<C-t>` | open it beside, below, in a tab |
| `Y` | copy `path:line`, in visual mode `path:from-to` |
| `<C-w>h` / `<C-w>l` | to the list / to the code |
| `c` | in the list: who calls this one |

## Options

The defaults:

```lua
require("shoulderpeek").setup({
	width = 0.8, -- share of the screen
	height = 0.6, -- share of the screen; less when that would cover the line you peek from
	min_height = 12, -- lines
	list_width = 0.35, -- share of the window
	border = "rounded",
	zindex = 45,
	hints = true, -- show the keys at the bottom of the window
	copy_path = "relative", -- "relative" to the current directory, or "absolute"
	keys = { -- a string, a list of strings, or false for none
		close = "q",
		back = "<C-o>",
		forward = "<C-i>",
		open = "<CR>",
		vsplit = "<C-v>",
		split = "<C-x>",
		tab = "<C-t>",
		copy = "Y",
		focus_list = "<C-w>h",
		focus_code = "<C-w>l",
		callers = "c",
	},
})
```

`:help shoulderpeek` has all of this inside Neovim.

Colors: `ShoulderpeekNormal`, `Border`, `Title`, `Library`, `Modified`, `Hint`, `Match`, `File`, `Folder`,
`Line` and `Caller`, all with the prefix `Shoulderpeek`.

## Tests

```sh
nvim --headless -u tests/minimal_init.lua -c "PlenaryBustedDirectory tests/ { minimal_init = 'tests/minimal_init.lua' }"
```

They need [plenary.nvim](https://github.com/nvim-lua/plenary.nvim), from lazy.nvim's folder or from `$PLENARY`.
