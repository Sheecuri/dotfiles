-- return {
--     "ellisonleao/gruvbox.nvim",
--     priority = 1000,
--     config = function()
--         require("gruvbox").setup({
--             transparent_mode = true,
--             overrides = {
--                 Pmenu = { bg = "NONE" },
--                 PmenuSbar = { bg = "NONE" },
--                 NormalFloat = { bg = "NONE" },
--                 FloatBorder = { bg = "NONE" },
--                 StatusLine = { bg = "NONE" },
--                 StatusLineNC = { bg = "NONE" },
--                 LspReferenceTarget = { bg = "NONE" },
--             },
--         })
--         vim.cmd.colorscheme("gruvbox")
--     end
-- }

-- return {
--     "rebelot/kanagawa.nvim",
--     config = function()
--         require("kanagawa").setup({
--             transparent = true,
--         })
--         overrides = function(colors)
--                 local theme = colors.theme
--                 return {
--                     NormalFloat = { bg = "none" },
--                     FloatBorder = { bg = "none" },
--                     FloatTitle = { bg = "none" },
--
--                     -- Save an hlgroup with dark background and dimmed foreground
--                     -- so that you can use it where your still want darker windows.
--                     -- E.g.: autocmd TermOpen * setlocal winhighlight=Normal:NormalDark
--                     NormalDark = { fg = theme.ui.fg_dim, bg = theme.ui.bg_m3 },
--
--                     -- Popular plugins that open floats will link to NormalFloat by default;
--                     -- set their background accordingly if you wish to keep them dark and borderless
--                     LazyNormal = { bg = theme.ui.bg_m3, fg = theme.ui.fg_dim },
--                     MasonNormal = { bg = theme.ui.bg_m3, fg = theme.ui.fg_dim },
--                 }
--             end,
--             vim.cmd.colorscheme("kanagawa")
--     end
-- }

return {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    config = function()
        require("catppuccin").setup({
            flavour = "auto",
            transparent_background = true,
            float = {
                transparent = true,
                solid = false,
            },
            integrations = {
                snacks = true,
            },
        })
        vim.cmd.colorscheme("catppuccin-mocha")
    end
}
