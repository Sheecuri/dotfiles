-- claude-worktree.nvim
--
-- Work with the git worktrees Claude Code creates under `.claude/worktrees/`
-- from inside Neovim: see which agent is running, which one is waiting for an
-- answer, switch into one, review its diff, resume its session, throw it away.
--
-- Requires snacks.nvim (picker, notifier, terminal). diffview.nvim and oil.nvim
-- are used when present.
--
--   require("claude-worktree").open()      -- the picker
--   require("claude-worktree").create()    -- new worktree + session
--   require("claude-worktree").waiting()   -- jump to whatever is blocked
--
-- See README.md next to this file for the key map.

local M = {}

---@param opts? ClaudeWorktree.Config
function M.setup(opts)
    require("claude-worktree.core").setup(opts)
end

--- Open the worktree picker.
---@param opts? {root?:string}
function M.open(opts)
    require("claude-worktree.picker").open(opts)
end

--- Create a new Claude worktree (prompts for a name) and switch into it.
---@param opts? {name?:string, launch?:boolean}
function M.create(opts)
    require("claude-worktree.core").create(opts)
end

--- Switch the editor into a worktree path.
---@param path string
function M.switch(path)
    require("claude-worktree.core").switch(path)
end

--- Jump to the tmux window running Claude for this repo. Without an argument
--- it uses the current working directory, so it works straight from oil.
--- Offers to open a window when the repo has none.
---@param item? ClaudeWorktree.Item|{path:string}
function M.tmux(item)
    local tmux = require("claude-worktree.tmux")
    item = item or { path = vim.fs.normalize(vim.uv.cwd() or ".") }

    local jumped = tmux.jump(item.path)
    if jumped ~= false then
        return -- jumped, or already reported why it could not
    end
    vim.ui.select({ "Open a Claude window here", "Cancel" }, {
        prompt = "No tmux window running Claude for this repo.",
    }, function(choice)
        if choice == "Open a Claude window here" then
            tmux.open_session(item)
        end
    end)
end

--- Drop administrative files of worktrees whose directory is gone.
function M.prune()
    require("claude-worktree.core").prune()
end

--- All Claude worktrees of the current repo.
---@return ClaudeWorktree.Item[]
function M.list()
    local core = require("claude-worktree.core")
    local root = core.root()
    return root and core.list(root) or {}
end

--- Switch straight to the worktree whose session is blocked on you.
--- With several, opens the picker instead of guessing.
function M.waiting()
    local core = require("claude-worktree.core")
    local blocked = vim.tbl_filter(function(item)
        return item.status == "blocked"
    end, M.list())

    if #blocked == 0 then
        Snacks.notify.info("No Claude session is waiting for you")
        return
    end
    if #blocked > 1 then
        M.open()
        return
    end
    core.switch(blocked[1].path)
    local detail = blocked[1].job and blocked[1].job.detail
    if detail then
        Snacks.notify.warn(detail, { title = blocked[1].label })
    end
end

return M
