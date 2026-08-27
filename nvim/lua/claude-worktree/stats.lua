-- Per-worktree ahead/behind and dirty counts.
--
-- `git status` on a large repo is slow enough to be felt when it runs once per
-- worktree, so the picker opens with whatever is cached and these numbers are
-- filled in asynchronously afterwards.

local M = {}

---@class ClaudeWorktree.Stats
---@field ahead? number   commits on the worktree branch that the base ref lacks
---@field behind? number  commits on the base ref the worktree branch lacks
---@field dirty? number   uncommitted (including untracked) entries

---@type table<string, ClaudeWorktree.Stats>
M.cache = {}

---@param path string
---@return ClaudeWorktree.Stats
function M.get(path)
    return M.cache[path] or {}
end

function M.clear()
    M.cache = {}
end

--- Collect stats for every path, then call `on_done` on the main loop.
--- Safe to call with an empty list.
---@param paths string[]
---@param base string
---@param on_done fun()
function M.collect(paths, base, on_done)
    local pending = 0
    local function done()
        pending = pending - 1
        if pending == 0 then
            vim.schedule(on_done)
        end
    end

    -- Callbacks cannot run before this function yields, so incrementing
    -- `pending` alongside each spawn is race-free.
    for _, path in ipairs(paths) do
        local entry = M.cache[path] or {}
        M.cache[path] = entry
        pending = pending + 2

        vim.system({ "git", "status", "--porcelain" }, { cwd = path, text = true }, function(res)
            if res.code == 0 then
                local n = 0
                for _ in (res.stdout or ""):gmatch("[^\n]+") do
                    n = n + 1
                end
                entry.dirty = n
            end
            done()
        end)

        vim.system(
            { "git", "rev-list", "--left-right", "--count", base .. "...HEAD" },
            { cwd = path, text = true },
            function(res)
                if res.code == 0 then
                    local behind, ahead = (res.stdout or ""):match("(%d+)%s+(%d+)")
                    entry.behind, entry.ahead = tonumber(behind), tonumber(ahead)
                end
                done()
            end
        )
    end

    if pending == 0 then
        vim.schedule(on_done)
    end
end

return M
