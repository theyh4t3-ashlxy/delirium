# nvim

lua config on `lazy.nvim`, mapped to `ijkl` instead of `hjkl` because changing three hundred years of arrow muscle memory is optional and my right hand already sits on `jkl;` when typing anyway.

exit with `:qa!` or pull the charger if you ignore everything below and walk into this blind.

## the `ijkl` remap and `roast.lua`

> "wait ashley!! you swapped `i` off insert mode?! how do you even type?!"

`h` and `H` take insert (`h` before cursor, `H` start of line), while directional movement sits on an inverted-T like every PC game since 1998:

- `i` = up (`gk`)
- `k` = down (`gj`)
- `j` = left (`h`)
- `l` = right (`l`)
- `I` / `K` = jump 5 lines up / down
- `J` / `L` = start / end of line

if muscle memory blanks out, `:Help`, `:Cheatsheet`, or `<leader>?` pops open a floating cheatsheet (`cheatsheet.lua`), while real `:help` stays untouched. if your hand still wanders over to the physical arrow keys at 2 am, `roast.lua` catches the keypress and sends a desktop notification calling you a lost vscode tourist until you switch back. toggle it off with `:RoastToggle` or `<leader>rt` when it starts annoying you during actual debugging.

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

- `init.lua`: bootstraps `lazy.nvim` and loads `lua/config/` + `lua/plugins/`.
- `lazy-lock.json`: pinned plugin commits so an upstream update does not silently break completion overnight.
- `lua/config/`:
  - `keybinds.lua`: `ijkl` movement, splits, visual line shifting, cheatsheet/roast toggles.
  - `options.lua`: relative numbers, 4-space tabs, `unnamedplus` clipboard, persistent undo (`swapfile = false`).
  - `lsp-keymaps.lua`: diagnostics, go-to-definition, hover, rename.
  - `roast.lua`: arrow-key trap and desktop notification spam.
  - `cheatsheet.lua`: floating `ijkl` guide.
  - `statusline.lua`: lightweight fallback statusline.
  - `theme.lua`: ANSI `0` to `15` highlights (`termguicolors = false`) inheriting wallpaper updates live from `kitty` `SIGUSR1`.
  - `colors.lua` & `lua/plugins/color.lua`: ANSI `lualine` wiring plus `matugen`-generated truecolor fallback if `:set termguicolors` is turned on (`colors.lua` is gitignored).
  - `lazy.lua`: plugin manager setup.
- `lua/plugins/`: `lsp/`, `nvim-cmp.lua`, `treesitter.lua`, `telescope.lua`, `neotree.lua`, `render-markdown.lua`, `markdown-preview.lua`, `which-key.lua`, `gitsigns.lua`, `autopairs.lua`, `color.lua`.
