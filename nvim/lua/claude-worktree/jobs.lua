-- Reads Claude Code's background-job state so the picker can tell you *which*
-- worktree wants something from you.
--
-- Layout (Claude Code 2.1.x):
--   ~/.claude/jobs/<short-id>/state.json   one file per background session
--   ~/.claude/jobs/<short-id>/timeline.jsonl
--
-- `state.json` carries `state` ("working" | "blocked" | "done" | "stopped"),
-- a human `detail` line, the auto-generated `name`, the `sessionId` (usable
-- with `claude --resume`) and `linkScanPath`, which points into
-- ~/.claude/projects/<encoded-cwd>/. That encoded cwd is how a job is matched
-- back to a worktree: `cwd` alone is not enough, because a session that called
-- EnterWorktree keeps its *original* cwd there.

local M = {}

--- Claude encodes an absolute path into a projects-dir name by replacing
--- every "/" and "." with "-":
---   /home/u/repo/.claude/worktrees/x  ->  -home-u-repo--claude-worktrees-x
---@param path string
---@return string
function M.encode(path)
    return (vim.fs.normalize(path):gsub("[/.]", "-"))
end

---@return string
local function jobs_dir()
    local root = vim.env.CLAUDE_CONFIG_DIR
    if root and root ~= "" then
        return vim.fs.normalize(root) .. "/jobs"
    end
    return vim.fs.normalize(vim.env.HOME .. "/.claude") .. "/jobs"
end

---@class ClaudeWorktree.Job
---@field id string          short job id (the directory name)
---@field state string       "working" | "blocked" | "done" | "stopped" | ...
---@field detail? string     what it is doing / what it is waiting for
---@field name? string       auto-generated job name
---@field intent? string     the prompt the job was started with
---@field session_id? string usable with `claude --resume`
---@field tokens? number
---@field updated_at number  epoch seconds, from state.json's mtime
---@field key? string        encoded path of the directory the session works in

---@param dir string
---@return ClaudeWorktree.Job?
local function read_job(dir)
    local file = dir .. "/state.json"
    local stat = vim.uv.fs_stat(file)
    if not stat then
        return nil
    end
    local ok, content = pcall(vim.fn.readfile, file)
    if not ok or not content or #content == 0 then
        return nil
    end
    local decoded
    ok, decoded = pcall(vim.json.decode, table.concat(content, "\n"))
    if not ok or type(decoded) ~= "table" then
        return nil
    end

    -- Prefer linkScanPath: it reflects where the session actually works after
    -- EnterWorktree, while `cwd` stays at the directory it was started from.
    local key ---@type string?
    if type(decoded.linkScanPath) == "string" then
        key = vim.fs.basename(vim.fs.dirname(decoded.linkScanPath))
    end
    if not key and type(decoded.cwd) == "string" then
        key = M.encode(decoded.cwd)
    end

    return {
        id = vim.fs.basename(dir),
        state = decoded.state or "unknown",
        detail = decoded.detail,
        name = decoded.name,
        intent = decoded.intent,
        session_id = decoded.sessionId or decoded.resumeSessionId,
        tokens = decoded.tokens,
        updated_at = stat.mtime and stat.mtime.sec or 0,
        key = key,
    }
end

--- All known background jobs, keyed by encoded working directory.
--- When several jobs share a directory the most recently updated one wins.
---@return table<string, ClaudeWorktree.Job>
function M.by_path()
    local map = {} ---@type table<string, ClaudeWorktree.Job>
    local dir = jobs_dir()
    if not vim.uv.fs_stat(dir) then
        return map
    end
    for name, type_ in vim.fs.dir(dir) do
        if type_ == "directory" then
            local job = read_job(dir .. "/" .. name)
            if job and job.key then
                local prev = map[job.key]
                if not prev or job.updated_at > prev.updated_at then
                    map[job.key] = job
                end
            end
        end
    end
    return map
end

return M
