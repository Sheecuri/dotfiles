return {
    'Mathijs-Bakker/godotdev.nvim',
    ft = { "gd", "gdshader", "gdresource" },
    dependencies = { 'nvim-lspconfig', 'nvim-dap', 'nvim-dap-ui', 'nvim-treesitter' },
    config = function()
        vim.fn.serverstart("/tmp/godot.nvim")
        require("godotdev").setup({
            autostart_editor_server = false,
        })
    end,
}
