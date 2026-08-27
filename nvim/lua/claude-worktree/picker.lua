-- The Snacks picker: one list of every Claude Code worktree in this repo,
-- sorted so the ones waiting for you come first.

local core = require("claude-worktree.core")
local git = require("claude-worktree.git")
local stats = require("claude-worktree.stats")

local M = {}

local align = function(text, width, opts)
    return Snacks.picker.util.align(text or "", width, opts)
end

---@type table<string, string[]>
local preview_cache = {}

--- The lines shown in the preview pane for one worktree.
---@param item ClaudeWorktree.Item
---@param base string
---@return string[]
function M.preview_lines(item, base)
    local key = table.concat({ item.path, item.head or "", item.status, item.label }, "@")
    if preview_cache[key] then
        return preview_cache[key]
    end

    local st = stats.get(item.path)
    local lines = {} ---@type string[]
    local function add(label, value)
        if value and value ~= "" then
            lines[#lines + 1] = ("%-9s %s"):format(label, value)
        end
    end

    if item.label ~= item.name then
        add("Session", item.label)
    end
    add("Worktree", item.root and (item.name .. "   (main worktree)") or item.name)
    add("Branch", item.branch or ("(detached at " .. (item.head or ""):sub(1, 8) .. ")"))
    add("Path", vim.fn.fnamemodify(item.path, ":~"))

    local against = base
    if st.ahead or st.behind then
        against = ("%s   %d ahead, %d behind"):format(against, st.ahead or 0, st.behind or 0)
    end
    add("Base", against)
    if st.dirty and st.dirty > 0 then
        add("Dirty", st.dirty .. " uncommitted " .. (st.dirty == 1 and "entry" or "entries"))
    end

    if item.job then
        local job = item.job
        add("State", ("%s   %s"):format(core.STATUS[item.status].label, job.detail or ""))
        add("Job", job.id)
        if job.tokens then
            add("Tokens", tostring(job.tokens))
        end
        if job.intent then
            local first = vim.split(vim.trim(job.intent), "\n")[1]
            add("Task", #first > 200 and (first:sub(1, 200) .. "…") or first)
        end
    else
        add("State", core.STATUS[item.status].label)
    end
    if item.locked then
        add("Lock", ("pid %s%s"):format(item.pid or "?", item.stale_lock and "  (stale)" or "  (running)"))
    end
    if item.prunable then
        add("Note", "prunable — the directory is gone")
    end

    local ok, status = git.run({ "status", "--short", "--branch" }, item.path)
    if ok and vim.trim(status) ~= "" then
        lines[#lines + 1] = ""
        vim.list_extend(lines, vim.split(vim.trim(status), "\n"))
    end

    local dok, diff = git.run({ "diff", "--stat", base .. "...HEAD" }, item.path)
    if dok and vim.trim(diff) ~= "" then
        local stat = vim.split(vim.trim(diff), "\n")
        lines[#lines + 1] = ""
        if #stat > 41 then
            -- keep the head of the file list and the "N files changed" summary
            local summary = table.remove(stat)
            stat = vim.list_slice(stat, 1, 40)
            stat[#stat + 1] = ("  … %d more files"):format(#vim.split(vim.trim(diff), "\n") - 41)
            stat[#stat + 1] = summary
        end
        vim.list_extend(lines, stat)
    end

    preview_cache[key] = lines
    return lines
end

--- One row in the picker list.
---@param item ClaudeWorktree.Item
---@return snacks.picker.Highlight[]
function M.format(item)
    local status = core.STATUS[item.status]
    local st = stats.get(item.path)
    local ret = {} ---@type snacks.picker.Highlight[]

    ret[#ret + 1] = { item.current and "▸" or " ", "Special" }
    ret[#ret + 1] = { " " .. status.icon .. " ", status.hl }
    local label = item.root and (item.label .. " (root)") or item.label
    local label_hl = item.root and "Directory" or (item.managed and "Title" or "NonText")
    ret[#ret + 1] = { align(label, 40, { truncate = true }), label_hl }
    ret[#ret + 1] = { " " }
    ret[#ret + 1] = { align(item.branch or "(detached)", 30, { truncate = true }), "Special" }

    local ahead = st.ahead and st.ahead > 0 and ("+" .. st.ahead) or ""
    local behind = st.behind and st.behind > 0 and ("-" .. st.behind) or ""
    ret[#ret + 1] = { align(ahead, 5, { align = "right" }), "Added" }
    ret[#ret + 1] = { align(behind, 7, { align = "right" }), "Removed" }
    ret[#ret + 1] = { align(st.dirty and st.dirty > 0 and ("*" .. st.dirty) or "", 7, { align = "right" }), "Changed" }

    local detail = item.job and (item.job.detail or item.job.name) or nil
    if detail then
        detail = vim.split(vim.trim(detail), "\n")[1]
        if vim.fn.strchars(detail) > 70 then
            detail = vim.fn.strcharpart(detail, 0, 69) .. "…"
        end
        ret[#ret + 1] = { "  " .. detail, "Comment" }
    end
    return ret
end

--- Open the Claude worktree picker.
---@param opts? {root?:string}
function M.open(opts)
    opts = opts or {}
    local root = opts.root or core.root()
    if not root then
        Snacks.notify.error("Not inside a git repository")
        return
    end
    local base = core.base(root)
    preview_cache = {}

    local initial = core.list(root)
    local paths = vim.tbl_map(function(item)
        return item.path
    end, initial)
    if #initial == 0 then
        Snacks.notify.info("No Claude worktrees in " .. vim.fn.fnamemodify(root, ":~"))
    end

    local picker ---@type snacks.Picker
    picker = Snacks.picker.pick({
        source = "claude_worktrees",
        title = "Claude Worktrees  (" .. vim.fn.fnamemodify(root, ":t") .. ")",
        finder = function()
            local items = initial or core.list(root)
            initial = nil -- refreshes re-read from git
            return items
        end,
        format = M.format,
        preview = function(ctx)
            ctx.preview:reset()
            ctx.preview:set_title(ctx.item.label)
            ctx.preview:set_lines(M.preview_lines(ctx.item, base))
            ctx.preview:highlight({ ft = "git" })
        end,
        confirm = function(p, item)
            p:close()
            if item then
                core.switch(item.path)
            end
        end,
        actions = {
            cw_diff = {
                desc = "Review diff against base",
                action = function(p, item)
                    if not item then
                        return
                    end
                    p:close()
                    core.diff(item)
                end,
            },
            cw_claude = {
                desc = "Open/resume Claude session here",
                action = function(p, item)
                    if not item then
                        return
                    end
                    p:close()
                    core.claude(item)
                end,
            },
            cw_tmux = {
                desc = "Jump to the tmux window running Claude",
                action = function(p, item)
                    if not item then
                        return
                    end
                    p:close()
                    require("claude-worktree").tmux(item)
                end,
            },
            cw_tmux_session = {
                desc = "Open this session in a new tmux window",
                action = function(p, item)
                    if not item then
                        return
                    end
                    p:close()
                    require("claude-worktree.tmux").open_session(item)
                end,
            },
            cw_create = {
                desc = "New Claude worktree",
                action = function(p)
                    p:close()
                    core.create()
                end,
            },
            cw_delete = {
                desc = "Remove worktree",
                action = function(p, item)
                    if not item then
                        return
                    end
                    core.delete(item, function()
                        preview_cache = {}
                        pcall(function()
                            p:refresh()
                        end)
                    end)
                end,
            },
            cw_toggle_other = {
                desc = "Toggle hand-made worktrees",
                action = function(p)
                    core.config.include_other = not core.config.include_other
                    pcall(function()
                        p:refresh()
                    end)
                end,
            },
        },
        win = {
            input = {
                keys = {
                    ["<a-v>"] = { "cw_diff", mode = { "i", "n" } },
                    ["<a-c>"] = { "cw_claude", mode = { "i", "n" } },
                    ["<a-t>"] = { "cw_tmux", mode = { "i", "n" } },
                    ["<a-s>"] = { "cw_tmux_session", mode = { "i", "n" } },
                    ["<a-n>"] = { "cw_create", mode = { "i", "n" } },
                    ["<a-x>"] = { "cw_delete", mode = { "i", "n" } },
                    ["<a-o>"] = { "cw_toggle_other", mode = { "i", "n" } },
                },
            },
        },
    })

    -- `git status` per worktree is too slow to block the picker on, so the list
    -- opens immediately and the counts land in a second.
    stats.collect(paths, base, function()
        preview_cache = {}
        if picker and picker:is_active() then
            pcall(function()
                picker:refresh()
            end)
        end
    end)

    return picker
end

return M
