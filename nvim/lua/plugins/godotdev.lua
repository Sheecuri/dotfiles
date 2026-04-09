return {
    'Mathijs-Bakker/godotdev.nvim',
    ft = { "gd", "gdshader", "gdresource" },
    dependencies = { 'nvim-lspconfig', 'nvim-dap', 'nvim-dap-ui' },
    config = function()
        vim.fn.serverstart("/tmp/godot.nvim")
        require("godotdev").setup({
            autostart_editor_server = false,
        })
    end,
}
