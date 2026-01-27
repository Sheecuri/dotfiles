return {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    dependencies = {
        "nvim-lua/plenary.nvim",
        "nvim-tree/nvim-web-devicons", -- not strictly required, but recommended
        "MunifTanjim/nui.nvim",
        "folke/snacks.nvim",
    },
    lazy = false, -- neo-tree will lazily load itself
    ---@module "neo-tree"
    ---@type neotree.Config?
    opts = {
        -- add options here
    },
    config = function()
        -- If you want icons for diagnostic errors, you'll need to define them somewhere.
        -- In Neovim v0.10+, you can configure them in vim.diagnostic.config(), like:
        require("neo-tree").setup({
            filesystem = {
                window = {
                    mapping = {
                        ["<space>"] = {
                            "toggle_node",
                            nowait = false,
                        },
                    }
                }
            },
            sources = {
                "filesystem",
                "buffers",
                "git_status",
                "document_symbols",
            },
            source_selector = {
                winbar = true,
                sources = {
                    { source = "filesystem" },
                    { source = "buffers" },
                    { source = "git_status" },
                    { source = "document_symbols" },
                },
                truncation_character = "…",
            },
        })
        vim.diagnostic.config({
            signs = {
                text = {
                    [vim.diagnostic.severity.ERROR] = '',
                    [vim.diagnostic.severity.WARN] = '',
                    [vim.diagnostic.severity.INFO] = '',
                    [vim.diagnostic.severity.HINT] = '󰌵',
                },
            }
        })

        vim.keymap.set("n", "<C-n>", "<Cmd>Neotree toggle<CR>")
    end
}
