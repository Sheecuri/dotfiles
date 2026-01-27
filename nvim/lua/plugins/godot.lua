return {
    "habamax/vim-godot",
    ft = { "gdscript", "godot_resource" },
    config = function()
        -- Godot executable path (adjust if needed)
        vim.g.godot_executable = "godot4" -- or "godot" depending on your system

        -- Add useful Godot commands and keybindings
        local godot_group = vim.api.nvim_create_augroup("GodotTools", { clear = true })

        vim.api.nvim_create_autocmd("FileType", {
            group = godot_group,
            pattern = { "gdscript", "godot_resource" },
            callback = function()
                local opts = { buffer = true, silent = true }

                -- Function to find project.godot
                local function find_godot_project()
                    local path = vim.fn.expand("%:p:h")
                    while path ~= "/" do
                        if vim.fn.filereadable(path .. "/project.godot") == 1 then
                            return path
                        end
                        path = vim.fn.fnamemodify(path, ":h")
                    end
                    return nil
                end

                -- Run the game
                vim.keymap.set("n", "<F4>", function()
                    local project_path = find_godot_project()
                    if project_path then
                        vim.cmd("!" .. vim.g.godot_executable .. " --path " .. project_path .. " &")
                    else
                        vim.notify("project.godot not found", vim.log.levels.ERROR)
                    end
                end, vim.tbl_extend("force", opts, { desc = "Run Godot Game" }))

                -- Open in Godot Editor
                vim.keymap.set("n", "<F6>", function()
                    local project_path = find_godot_project()
                    if project_path then
                        vim.cmd("!" .. vim.g.godot_executable .. " --path " .. project_path .. " --editor &")
                    else
                        vim.notify("project.godot not found", vim.log.levels.ERROR)
                    end
                end, vim.tbl_extend("force", opts, { desc = "Open Godot Editor" }))

                -- Run current scene
                vim.keymap.set("n", "<F9>", function()
                    local project_path = find_godot_project()
                    local current_file = vim.fn.expand("%:p")
                    if project_path and current_file:match("%.tscn$") then
                        vim.cmd("!" .. vim.g.godot_executable .. " --path " .. project_path .. " " .. current_file .. " &")
                    else
                        vim.notify("Not a scene file or project not found", vim.log.levels.WARN)
                    end
                end, vim.tbl_extend("force", opts, { desc = "Run Current Scene" }))
            end,
        })

        -- Set indentation for GDScript (follows Python-style)
        vim.api.nvim_create_autocmd("FileType", {
            group = godot_group,
            pattern = "gdscript",
            callback = function()
                vim.opt_local.expandtab = false  -- Use tabs
                vim.opt_local.tabstop = 4
                vim.opt_local.shiftwidth = 4
                vim.opt_local.softtabstop = 4
            end,
        })
    end,
}
