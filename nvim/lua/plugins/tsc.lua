return {
    "dmmulroy/tsc.nvim",
    config = function()
        require('tsc').setup({
            use_trouble_qflist = true,
            use_diagnostics = true,
            run_as_monorepo = true,
        })
    end
}
