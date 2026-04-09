local lazy = require("packagemanager/lazy")

return require("lazy").setup({
    lazy.eagerly({
        require("plugins/oil"),
        require("plugins/colorschema"),
        require("plugins/harpoon"),
        require("plugins/lazydev"),
        require("plugins/snacks"),
    }),
    lazy.on_buf_read({
        require("lsp"),
        require("plugins/treesitter"),
        require("plugins/todo-comments"),
        require("plugins/gitsigns"),
        require("plugins/statusline"),
        require("plugins/markdown-renderer"),
        require("plugins/fugitive"),
        require("plugins/conform"),
        require("plugins/which-key"),
        require("plugins/godotdev"),
    }),
    lazy.lazily({
        require("lsp.debugger"),
        require("lsp.debugger.js-dap"),
        require("plugins/trouble"),
        require("plugins/tsc"),
        require("plugins/tiny-inline-diagnostic"),
        require("plugins/nvim-origami"),
        require("plugins/outline"),
    }),
    lazy.on_insert_enter({
        require("plugins/blink"),
        require("plugins/snippets"),
        require("plugins/flash"),
    }),
    -- lazy.on_idle({}),
})
