require("core")
require("packagemanager")
require("keymaps")
require("autocmds")

-- TODO: Move
require("oil").setup({
    keymaps = {
        ["<C-s>"] = false,
        ["<C-h>"] = false,
        ["<C-t>"] = false,
        ["<C-p>"] = false,
        ["<C-c>"] = false,
        ["<C-l>"] = false,
    }
})
