# nvim

my lua config on `lazy.nvim`. movement is on `ijkl` and not `hjkl`, because my right hand already sits on `jkl;` and rewiring arrow muscle memory felt pointless.

quit with `:qa!` if you got here by accident.

## the `ijkl` remap and `roast.lua`

`h` and `H` handle insert (`h` before cursor, `H` start of line), but directional keys sit in an inverted-T like normal pc games:

- `i` = up (`gk`)
- `k` = down (`gj`)
- `j` = left (`h`)
- `l` = right (`l`)
- `I` / `K` = jump 5 lines up / down
- `J` / `L` = start / end of line

`:Help`, `:Cheatsheet`, or `<leader>?` pops open a floating cheatsheet (`cheatsheet.lua`), while real `:help` still works normally. if you still hit physical arrow keys then `roast.lua` sends a desktop notification calling you a lost vscode tourist (yes i kept it). `:RoastToggle` or `<leader>rt` turns it off when it stops being funny.

## default keys (`leader` = space)

| keys | what it does |
|---|---|
| `:Help` / `:Cheatsheet` / `<leader>?` | open or close the `ijkl` modal |
| `:RoastToggle` / `<leader>rt` | toggle arrow-key insult notifications |
| `h` / `H` | insert before cursor / start of line |
| `<leader>e` or `<C-n>` | toggle `neo-tree` sidebar |
| `<leader>sv` / `<leader>sh` / `<leader>sx` | vertical split / horizontal split / close split |
| `Alt-i/k/j/l` | switch split focus (and move selected lines up/down in visual mode) |
| `<leader>mr` / `<leader>mp` | inline markdown rendering / browser preview |
| `<leader>j` | join current line with next |

## file tree

- `init.lua` bootstraps `lazy.nvim` and loads `lua/config/` + `lua/plugins/`.
- `lazy-lock.json` pins plugin commits so updates dont break completion while im not looking.
- `lua/config/`
  - `keybinds.lua` has `ijkl` movement, splits, visual line shifting, cheatsheet, and roast toggles.
  - `options.lua` enables relative numbers, 4-space tabs, `unnamedplus` clipboard, and persistent undo (`swapfile = false`).
  - `lsp-keymaps.lua` wires diagnostics, go-to-definition, hover, and rename.
  - `roast.lua` traps arrow keys and fires notifications.
  - `cheatsheet.lua` renders the floating `ijkl` guide.
  - `statusline.lua` is my fallback statusline.
  - `theme.lua` maps ANSI `0` to `15` highlights (`termguicolors = false`), which lets `kitty` `SIGUSR1` update colors live.
  - `colors.lua` & `lua/plugins/color.lua` wire ANSI `lualine` plus `matugen` truecolor fallback if you enable `:set termguicolors` (`colors.lua` is gitignored).
  - `lazy.lua` bootstraps the plugin manager.
- `lua/plugins/` has `lsp/`, `nvim-cmp.lua`, `treesitter.lua` (still on `master` with a neovim `0.13` directive shim because `master` expected single nodes and `0.13` passes `TSNode[]`), `telescope.lua`, `neotree.lua`, `render-markdown.lua`, `markdown-preview.lua`, `which-key.lua`, `gitsigns.lua`, `autopairs.lua`, and `color.lua`.
