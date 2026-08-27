-- :ClaudeWorktree [open|new|waiting|prune] plus the default keymaps.
-- Kept free of requires so it costs nothing at startup.

if vim.g.loaded_claude_worktree then
    return
end
vim.g.loaded_claude_worktree = true

local subcommands = {
    open = function()
        require("claude-worktree").open()
    end,
    new = function(name)
        require("claude-worktree").create({ name = name ~= "" and name or nil })
    end,
    waiting = function()
        require("claude-worktree").waiting()
    end,
    tmux = function()
        require("claude-worktree").tmux()
    end,
    prune = function()
        require("claude-worktree").prune()
    end,
}

vim.api.nvim_create_user_command("ClaudeWorktree", function(args)
    local sub = args.fargs[1] or "open"
    local fn = subcommands[sub]
    if not fn then
        vim.notify("ClaudeWorktree: unknown subcommand " .. sub, vim.log.levels.ERROR)
        return
    end
    fn(table.concat(vim.list_slice(args.fargs, 2), " "))
end, {
    nargs = "*",
    desc = "Claude Code worktrees",
    complete = function(lead)
        return vim.tbl_filter(function(name)
            return name:find(lead, 1, true) == 1
        end, vim.tbl_keys(subcommands))
    end,
})

-- Default keymaps. Set `vim.g.claude_worktree_no_default_keymaps = true` before
-- startup to bind your own instead; existing maps are never overwritten.
if not vim.g.claude_worktree_no_default_keymaps then
    local maps = {
        { "<leader>gc", subcommands.open, "Claude Worktrees" },
        { "<leader>gC", subcommands.new, "Claude Worktree: new" },
        { "<leader>ga", subcommands.waiting, "Claude Worktree: waiting for me" },
        { "<leader>gt", subcommands.tmux, "Claude Worktree: tmux window" },
    }
    for _, map in ipairs(maps) do
        local lhs, rhs, desc = map[1], map[2], map[3]
        -- maparg(), not mapcheck(): mapcheck() also reports a hit when a
        -- *shorter* mapping is a prefix of what we ask about, and a config that
        -- maps <Space> to <Nop> would make every leader key look taken.
        -- maparg() does not expand <leader>, so do that here.
        local probe = lhs:gsub("<leader>", vim.g.mapleader or "\\")
        if vim.tbl_isempty(vim.fn.maparg(probe, "n", false, true)) then
            vim.keymap.set("n", lhs, function()
                rhs("")
            end, { desc = desc })
        end
    end
end
