require("vim._core.ui2").enable({})

vim.g.netrw_banner = 0                  -- disable banner in file explorer
vim.opt.nu = true                       -- display line numbers
vim.opt.relativenumber = true           -- display relative line numbers
vim.opt.tabstop = 4                     -- tab width display
vim.opt.softtabstop = 4                 -- tab stops in insert mode
vim.opt.shiftwidth = 4                  -- space for auto indentation
vim.opt.expandtab = true                -- use space on <Tab> press
vim.opt.wrap = false                    -- wrap lines which are longer than the window
vim.opt.smartindent = true              -- auto indent on new line when needed
vim.opt.inccommand = "split"            -- display summary of commands (like substitute)
vim.opt.splitbelow = true               -- split next window below
vim.opt.splitright = true               -- split next window right
vim.opt.ignorecase = true               -- ignore case on search
vim.opt.smartcase = true                -- case sensitive if search contains both cases
vim.opt.laststatus = 3                  -- keep on status bar on multi window
vim.opt.clipboard:append("unnamedplus") -- use system clipoard
vim.opt.isfname:append("@-@")           -- accept @ in filenames
vim.opt.signcolumn = "yes"              -- add space for display sign on the left
vim.opt.termguicolors = true            -- enforce 24-bit RGB color

vim.opt.completeopt = "menuone,noselect,fuzzy,nosort" -- completion: single menu, no auto-select, fuzzy, preserve order
vim.opt.shortmess:append("c")                         -- suppress completion messages in cmdline

vim.opt.list = true
vim.opt.listchars = {
  space = "·",
  tab = "→ ",
  trail = "•",  -- trailing spaces
  nbsp = "␣",   -- non-breaking space
}

vim.api.nvim_create_autocmd("TextYankPost", {
    desc = "Highlight when yanking text",
    callback = function()
        vim.hl.on_yank()
    end,
})

-- keymaps - reset cmd and remove highlighting if any
vim.keymap.set("i", "<C-c>", "<Esc>", { desc = "Exit insert mode" })
vim.keymap.set("n", "<C-c>", ":nohl<CR>", { desc = "Clear search highlighting" })

-- keymaps - move lines
vim.keymap.set("n", "<M-Up>", ":m .-2<CR>==",   { desc = "Move line up" })
vim.keymap.set("n", "<M-Down>", ":m .+1<CR>==", { desc = "Move line down" })

-- keymaps - select by moving
vim.keymap.set("n", "<S-Up>",    "v<Up>",    { desc = "Select up" })
vim.keymap.set("n", "<S-Down>",  "v<Down>",  { desc = "Select down" })
vim.keymap.set("n", "<S-Left>",  "v<Left>",  { desc = "Select left" })
vim.keymap.set("n", "<S-Right>", "v<Right>", { desc = "Select right" })
vim.keymap.set("v", "<S-Up>",    "<Up>",     { desc = "Extend selection up" })
vim.keymap.set("v", "<S-Down>",  "<Down>",   { desc = "Extend selection down" })
vim.keymap.set("v", "<S-Left>",  "<Left>",   { desc = "Extend selection left" })
vim.keymap.set("v", "<S-Right>", "<Right>",  { desc = "Extend selection right" })

-- Packages
vim.pack.add({
    "https://github.com/navarasu/onedark.nvim",
})

require('onedark').setup {
    style = 'darker'
}
require('onedark').load()