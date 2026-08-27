-- Thin git wrapper. Everything here is synchronous and cheap enough to run
-- while building the picker item list; the expensive per-worktree numbers live
-- in `stats.lua` and are collected asynchronously.

local M = {}

--- Run a git command. Returns ok, stdout, stderr.
---@param args string[]
---@param cwd? string
---@return boolean ok, string stdout, string stderr
function M.run(args, cwd)
    local cmd = { "git" }
    vim.list_extend(cmd, args)
    local res = vim.system(cmd, { cwd = cwd, text = true }):wait()
    return res.code == 0, res.stdout or "", res.stderr or ""
end

--- Run a git command and return its trimmed output, or nil when it failed / was empty.
---@param args string[]
---@param cwd? string
---@return string?
function M.line(args, cwd)
    local ok, out = M.run(args, cwd)
    if not ok then
        return nil
    end
    out = vim.trim(out)
    return out ~= "" and out or nil
end

--- Toplevel of the worktree containing `path` (defaults to cwd).
---@param path? string
---@return string?
function M.toplevel(path)
    local out = M.line({ "rev-parse", "--show-toplevel" }, path or vim.uv.cwd())
    return out and vim.fs.normalize(out) or nil
end

--- Root of the *main* worktree, even when called from inside a linked worktree.
--- This is the repo whose `.claude/worktrees/` directory Claude Code uses.
---@param path? string
---@return string?
function M.main_root(path)
    local common = M.line({ "rev-parse", "--path-format=absolute", "--git-common-dir" }, path or vim.uv.cwd())
    if not common then
        return nil
    end
    common = vim.fs.normalize(common)
    if common:match("/%.git$") then
        return (common:gsub("/%.git$", ""))
    end
    return vim.fs.dirname(common) -- bare repo: best effort
end

--- The ref new worktrees branch off and diffs are measured against.
--- Mirrors Claude Code's `worktree.baseRef` setting: "fresh" -> origin's default
--- branch, "head" -> whatever HEAD points at right now.
---@param root string
---@param base_ref? "fresh"|"head"
---@return string
function M.base_ref(root, base_ref)
    if base_ref == "head" then
        return M.line({ "rev-parse", "--abbrev-ref", "HEAD" }, root) or "HEAD"
    end
    local head = M.line({ "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD" }, root)
    if head then
        return (head:gsub("^refs/remotes/", ""))
    end
    for _, candidate in ipairs({ "origin/main", "origin/master", "main", "master" }) do
        if M.run({ "rev-parse", "--verify", "--quiet", candidate }, root) then
            return candidate
        end
    end
    return "HEAD"
end

--- Does a local branch with this name exist?
---@param branch string
---@param root string
---@return boolean
function M.branch_exists(branch, root)
    return (M.run({ "show-ref", "--verify", "--quiet", "refs/heads/" .. branch }, root))
end

---@class ClaudeWorktree.Raw
---@field path string
---@field head? string
---@field branch? string
---@field detached? boolean
---@field bare? boolean
---@field prunable? boolean
---@field locked? boolean
---@field lock_reason? string

--- Parse `git worktree list --porcelain` for the repo at `root`.
---@param root string
---@return ClaudeWorktree.Raw[] worktrees, string? err
function M.worktrees(root)
    local ok, out, err = M.run({ "worktree", "list", "--porcelain" }, root)
    if not ok then
        return {}, err
    end

    local items = {} ---@type ClaudeWorktree.Raw[]
    local cur ---@type ClaudeWorktree.Raw?
    local function flush()
        if cur and not cur.bare then -- a bare repo has no working tree
            items[#items + 1] = cur
        end
        cur = nil
    end

    for line in vim.gsplit(out, "\n", { plain = true }) do
        if line == "" then
            flush()
        else
            local key, val = line:match("^(%S+)%s*(.*)$")
            cur = cur or {}
            if key == "worktree" then
                cur.path = vim.fs.normalize(val)
            elseif key == "HEAD" then
                cur.head = val
            elseif key == "branch" then
                cur.branch = val:gsub("^refs/heads/", "")
            elseif key == "bare" then
                cur.bare = true
            elseif key == "detached" then
                cur.detached = true
            elseif key == "prunable" then
                cur.prunable = true
            elseif key == "locked" then
                -- `locked` carries the reason Claude Code writes:
                --   "claude session <name> (pid 1993655 start 66856570)"
                cur.locked = true
                cur.lock_reason = val ~= "" and val or nil
            end
        end
    end
    flush()
    return items
end

return M
