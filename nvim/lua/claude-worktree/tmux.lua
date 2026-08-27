-- Jumping to the tmux window that runs Claude for a given repo.
--
-- The layout this targets: one tmux session per repo, an editor window and a
-- window running `claude` inside it. Rather than hard-coding a window index,
-- the window is found by looking for a pane that actually runs claude with its
-- cwd inside the repo; the window name is only a fallback.
--
-- Note what this cannot do: the running Claude TUI owns its own session list,
-- and there is no CLI to focus one of its background jobs from outside. This
-- gets you to the window; picking the session there is still yours. Use
-- `open_session()` for a window that starts in one specific conversation.

local M = {}

---@class ClaudeWorktree.TmuxPane
---@field session string
---@field window string   window index
---@field pane string     pane index
---@field name string     window name
---@field cmd string      pane_current_command
---@field path string     pane_current_path

---@return boolean
function M.available()
    return vim.fn.executable(M.cmd()) == 1
end

--- True when Neovim itself runs inside tmux, so a client exists to switch.
---@return boolean
function M.inside()
    return (vim.env.TMUX or "") ~= ""
end

---@return string
function M.cmd()
    return require("claude-worktree.core").config.tmux.cmd
end

---@param args string[]
---@return boolean ok, string stdout
local function run(args)
    local cmd = { M.cmd() }
    vim.list_extend(cmd, args)
    local res = vim.system(cmd, { text = true }):wait()
    return res.code == 0, res.stdout or ""
end

--- Every pane on the server.
---@return ClaudeWorktree.TmuxPane[]
function M.panes()
    local ok, out = run({
        "list-panes",
        "-a",
        "-F",
        "#{session_name}\t#{window_index}\t#{pane_index}\t#{window_name}\t#{pane_current_command}\t#{pane_current_path}",
    })
    if not ok then
        return {}
    end
    local panes = {} ---@type ClaudeWorktree.TmuxPane[]
    for line in vim.gsplit(out, "\n", { plain = true }) do
        if line ~= "" then
            local parts = vim.split(line, "\t", { plain = true })
            if #parts >= 6 then
                panes[#panes + 1] = {
                    session = parts[1],
                    window = parts[2],
                    pane = parts[3],
                    name = parts[4],
                    cmd = parts[5],
                    path = vim.fs.normalize(parts[6]),
                }
            end
        end
    end
    return panes
end

---@param path string
---@param root string
---@return boolean
local function under(path, root)
    return path == root or path:sub(1, #root + 1) == root .. "/"
end

--- The pane running Claude for the repo at `root`, if there is one.
---
--- Every candidate must sit inside the repo itself. Anchoring on the tmux
--- session instead would be wrong: one session can hold panes from several
--- repos, and its window named "claude" then belongs to whichever repo it was
--- started in. Jumping to another repo's agent is worse than finding nothing,
--- so this errs towards nothing and lets the caller offer to open a window.
---
---@param root string
---@param prefer? string a path to favour over the repo root, e.g. the worktree
---@return ClaudeWorktree.TmuxPane?
function M.find(root, prefer)
    local cfg = require("claude-worktree.core").config.tmux
    local panes = M.panes()

    ---@param match fun(pane: ClaudeWorktree.TmuxPane): boolean
    ---@return ClaudeWorktree.TmuxPane?
    local function pick(match)
        local found ---@type ClaudeWorktree.TmuxPane?
        for _, pane in ipairs(panes) do
            if under(pane.path, root) and match(pane) then
                if prefer and pane.path == prefer then
                    return pane -- a Claude sitting in this very worktree wins
                end
                found = found or pane
            end
        end
        return found
    end

    -- a running claude first, its window name second
    return pick(function(pane)
        return pane.cmd == cfg.process
    end) or pick(function(pane)
        return pane.name == cfg.window
    end)
end

---@param pane ClaudeWorktree.TmuxPane
---@return string
local function target(pane)
    return ("%s:%s.%s"):format(pane.session, pane.window, pane.pane)
end

--- Focus a pane: select it, and pull the attached client over when the pane
--- lives in a different tmux session than the one we are in.
---@param pane ClaudeWorktree.TmuxPane
---@return boolean
function M.focus(pane)
    local ok = run({ "select-window", "-t", ("%s:%s"):format(pane.session, pane.window) })
    if ok then
        run({ "select-pane", "-t", target(pane) })
    end
    if M.inside() then
        run({ "switch-client", "-t", pane.session })
    end
    return ok
end

--- Jump to the Claude window for the repo containing `path`.
--- true: jumped. false: no such window, callers may offer to open one.
--- nil: something was wrong and the user has already been told.
---@param path string
---@return boolean?
function M.jump(path)
    local core = require("claude-worktree.core")
    if not M.available() then
        Snacks.notify.error("tmux not found (config.tmux.cmd = " .. M.cmd() .. ")")
        return nil
    end
    local root = core.root(path)
    if not root then
        Snacks.notify.error("Not inside a git repository")
        return nil
    end
    local pane = M.find(root, vim.fs.normalize(path))
    if not pane then
        return false
    end
    M.focus(pane)
    return true
end

--- The tmux session Neovim's own pane belongs to, if any.
---@return string?
function M.current_session()
    local pane = vim.env.TMUX_PANE
    if not pane or pane == "" then
        return nil
    end
    local ok, out = run({ "display-message", "-p", "-t", pane, "#{session_name}" })
    if not ok then
        return nil
    end
    out = vim.trim(out)
    return out ~= "" and out or nil
end

--- Arguments for the `new-window` that starts a session in `item`'s worktree.
--- Built apart from running it so the placement can be tested.
---@param item ClaudeWorktree.Item|{path:string, job?:ClaudeWorktree.Job}
---@return string[]
function M.new_window_args(item)
    local core = require("claude-worktree.core")
    local cfg = core.config.tmux

    local args = { "new-window", "-n", cfg.window, "-c", item.path }

    -- Place it next to this repo's Claude window when there is one, so the
    -- layout stays predictable. Otherwise land it in our own tmux session
    -- instead of letting tmux fall back to whichever session was used last.
    local root = core.root(item.path)
    local pane = root and M.find(root, item.path)
    if pane then
        vim.list_extend(args, { "-a", "-t", ("%s:%s"):format(pane.session, pane.window) })
    else
        local session = M.current_session()
        if session then
            vim.list_extend(args, { "-t", session .. ":" })
        end
    end

    local shell = { core.config.claude_cmd }
    if item.job and item.job.session_id then
        vim.list_extend(shell, { "--resume", item.job.session_id })
    end
    -- the command goes last, after every flag
    args[#args + 1] = table.concat(vim.tbl_map(vim.fn.shellescape, shell), " ")
    return args
end

--- Open a new tmux window running Claude in `item`'s worktree, resuming its
--- conversation when we know one. This is the deterministic way into a
--- specific session — unlike the shared Claude window, which we can only focus.
---@param item ClaudeWorktree.Item|{path:string, label?:string, job?:ClaudeWorktree.Job, live?:boolean, pid?:number}
function M.open_session(item)
    if not M.available() then
        Snacks.notify.error("tmux not found (config.tmux.cmd = " .. M.cmd() .. ")")
        return
    end

    local function start()
        if not run(M.new_window_args(item)) then
            Snacks.notify.error("tmux new-window failed")
        end
    end

    if item.live then
        vim.ui.select({ "Open anyway", "Cancel" }, {
            prompt = ("A Claude session is still running here (pid %s)."):format(item.pid or "?"),
        }, function(choice)
            if choice == "Open anyway" then
                start()
            end
        end)
        return
    end
    start()
end

return M
