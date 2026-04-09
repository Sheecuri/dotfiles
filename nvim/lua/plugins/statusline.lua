return {
    'nvim-lualine/lualine.nvim',
    dependencies = {
        'nvim-tree/nvim-web-devicons'
    },
    config = function()
        local colors = {
            fg     = '#bac2de',
            gray   = '#cdd6f4',
            black  = '#11111b',
            red    = '#f38ba8',
            green  = '#a6e3a1',
            blue   = '#89b4fa',
            yellow = '#f9e2af',
        }

        local transparent_theme = {
            normal = {
                a = { bg = colors.gray, fg = colors.black, gui = 'bold' },
                b = { bg = 'NONE', fg = colors.fg },
                c = { bg = 'NONE', fg = colors.gray },
            },
            insert = {
                a = { bg = colors.blue, fg = colors.black, gui = 'bold' },
                b = { bg = 'NONE', fg = colors.fg },
                c = { bg = 'NONE', fg = colors.gray },
            },
            visual = {
                a = { bg = colors.yellow, fg = colors.black, gui = 'bold' },
                b = { bg = 'NONE', fg = colors.fg },
                c = { bg = 'NONE', fg = colors.gray },
            },
            replace = {
                a = { bg = colors.red, fg = colors.black, gui = 'bold' },
                b = { bg = 'NONE', fg = colors.fg },
                c = { bg = 'NONE', fg = colors.gray },
            },
            command = {
                a = { bg = colors.green, fg = colors.black, gui = 'bold' },
                b = { bg = 'NONE', fg = colors.fg },
                c = { bg = 'NONE', fg = colors.gray },
            },
            inactive = {
                a = { bg = 'NONE', fg = colors.gray },
                b = { bg = 'NONE', fg = colors.gray },
                c = { bg = 'NONE', fg = colors.gray },
            },
        }

        require("lualine").setup {
            options = {
                icons_enabled = true,
                theme = transparent_theme,
                component_separators = { left = "", right = "" },
                section_separators = { left = "", right = "" },
                disabled_filetypes = {
                    statusline = {},
                    winbar = {},
                },
                ignore_focus = {},
                always_divide_middle = true,
                globalstatus = false,
                refresh = {
                    statusline = 100,
                    tabline = 1000,
                    winbar = 1000,
                }
            },
            sections = {
                lualine_a = { "mode" },
                lualine_b = { "branch", "diff", "diagnostics" },
                lualine_c = { { "filename", path = 1 } },
                lualine_x = { "encoding", "fileformat", "filetype" },
                lualine_y = { "progress" },
                lualine_z = { "location" }
            },
            inactive_sections = {
                lualine_a = {},
                lualine_b = {},
                lualine_c = { "filename" },
                lualine_x = { "location" },
                lualine_y = {},
                lualine_z = {}
            },
            tabline = {},
            winbar = {},
            inactive_winbar = {},
            extensions = {
                "fugitive",
                "oil",
                "mason",
                "nvim-dap-ui"
            }
        }
    end
}
