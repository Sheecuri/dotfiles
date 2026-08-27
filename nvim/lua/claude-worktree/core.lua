-- Everything the picker drives: listing Claude Code worktrees, switching into
-- them, creating and removing them, and (re)attaching a Claude session.

local git = require("claude-worktree.git")
local jobs = require("claude-worktree.jobs")
local stats = require("claude-worktree.stats")

local M = {}

---@class ClaudeWorktree.Config
local defaults = {
    --- Where Claude Code puts its worktrees, relative to the repo root.
    dir = ".claude/worktrees",
    --- Branch name for a new worktree: prefix .. name. Matches Claude Code's own naming.
    branch_prefix = "worktree-",
    --- "fresh" (branch off origin's default branch) or "head". nil reads
    --- `worktree.baseRef` from Claude Code's settings, defaulting to "fresh".
    base_ref = nil, ---@type "fresh"|"head"|nil
    --- Open a Claude session right after creating a worktree.
    launch_on_create = true,
    --- Executable used to start/resume a session.
    claude_cmd = "claude",
    --- Window config for that terminal.
    terminal = {
        win = { position = "float", width = 0.9, height = 0.9, border = "rounded" },
    },
    --- Finding the tmux window that runs Claude for a repo.
    tmux = {
        cmd = "tmux",
        --- pane_current_command that identifies a running Claude. Checked first.
        process = "claude",
        --- Window name, used when no Claude is running and for new windows.
        window = "claude",
    },
    --- What the picker puts in the name column: "session" uses the name the
    --- session carries in Claude Code (the one you can rename to an MR title)
    --- and falls back to the directory name; "worktree" always uses the
    --- directory name.
    label = "session", ---@type "session"|"worktree"
    --- Also list hand-made worktrees outside `.claude/worktrees`. The main
    --- worktree is always shown. Toggleable at runtime with <a-o> in the picker.
    include_other = false,
}

M.config = vim.deepcopy(defaults)

---@param opts? table
function M.setup(opts)
    M.config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

---@type table<string, {order:integer, icon:string, label:string, hl:string}>
local STATUS = {
    blocked = { order = 1, icon = "▲", label = "waiting", hl = "DiagnosticWarn" },
    working = { order = 2, icon = "●", label = "running", hl = "DiagnosticInfo" },
    live = { order = 3, icon = "◉", label = "session", hl = "DiagnosticInfo" },
    done = { order = 4, icon = "✓", label = "done", hl = "DiagnosticOk" },
    stopped = { order = 5, icon = "■", label = "stopped", hl = "DiagnosticError" },
    idle = { order = 6, icon = "○", label = "idle", hl = "NonText" },
}
M.STATUS = STATUS

---@param pid? number
---@return boolean
local function pid_alive(pid)
    if not pid then
        return false
    end
    local ok, res = pcall(vim.uv.kill, pid, 0)
    return ok and (res == 0 or res == true)
end

--- Read `worktree.baseRef` from Claude Code's settings; project settings win.
---@param root string
---@return "fresh"|"head"
local function configured_base_ref(root)
    if M.config.base_ref then
        return M.config.base_ref
    end
    local home = vim.env.CLAUDE_CONFIG_DIR
    home = (home and home ~= "") and home or (vim.env.HOME .. "/.claude")
    local files = {
        home .. "/settings.json",
        root .. "/.claude/settings.json",
        root .. "/.claude/settings.local.json",
    }
    local ref = "fresh"
    for _, file in ipairs(files) do
        if vim.uv.fs_stat(file) then
            local ok, content = pcall(vim.fn.readfile, file)
            if ok and content and #content > 0 then
                local decoded_ok, decoded = pcall(vim.json.decode, table.concat(content, "\n"))
                if decoded_ok and type(decoded) == "table" and type(decoded.worktree) == "table" then
                    ref = decoded.worktree.baseRef or ref
                end
            end
        end
    end
    return ref == "head" and "head" or "fresh"
end

--- Repo whose `.claude/worktrees/` we manage: the main worktree, so the picker
--- shows the same list whether you are in the repo or already inside a worktree.
---@param path? string
---@return string?
function M.root(path)
    return git.main_root(path) or git.toplevel(path)
end

--- The ref worktree diffs are measured against.
---@param root string
---@return string
function M.base(root)
    return git.base_ref(root, configured_base_ref(root))
end

---@class ClaudeWorktree.Item
---@field path string
---@field name string        path relative to `.claude/worktrees`, or the dir name
---@field label string       what the picker shows: the session name when there is one
---@field branch? string
---@field head? string
---@field detached? boolean
---@field prunable? boolean
---@field managed boolean    lives under `.claude/worktrees`
---@field root boolean       the main worktree, always listed
---@field current boolean    the editor is currently in it
---@field locked? boolean
---@field pid? number
---@field live boolean       a Claude process still holds the lock
---@field stale_lock boolean lock file left behind by a dead process
---@field job? ClaudeWorktree.Job
---@field status string      key into STATUS
---@field text string
---@field file string

--- All Claude worktrees of the repo at `root`.
---@param root string
---@return ClaudeWorktree.Item[]
function M.list(root)
    local prefix = root .. "/" .. M.config.dir .. "/"
    local current = git.toplevel()
    local by_path = jobs.by_path()
    local raw = git.worktrees(root)

    local items = {} ---@type ClaudeWorktree.Item[]
    for _, wt in ipairs(raw) do
        local managed = wt.path:sub(1, #prefix) == prefix
        -- The main worktree is always listed: it is the branch everything gets
        -- merged back into, and a session that leaves a worktree again reports
        -- its state from here.
        local is_root = wt.path == root
        if managed or is_root or M.config.include_other then
            local pid = wt.lock_reason and tonumber(wt.lock_reason:match("%(pid%s+(%d+)"))
            local live = pid_alive(pid)
            local job = by_path[jobs.encode(wt.path)]

            local status = "idle"
            if job and STATUS[job.state] then
                status = job.state
            elseif live then
                status = "live"
            end
            -- A stale lock is positive evidence that the session died mid-run,
            -- so a job still claiming "working" is really over. Without a lock
            -- we have no such evidence and trust what the job reports.
            if status == "working" and wt.locked and not live then
                status = "done"
            end

            local name = managed and wt.path:sub(#prefix + 1) or vim.fs.basename(wt.path)
            -- Worktree directory names age badly ("mr9591"); the session name is
            -- the one you renamed to something you still recognise. The root
            -- keeps its directory name — it is an anchor, not a task.
            local label = name
            if M.config.label ~= "worktree" and not is_root and job and job.name and job.name ~= "" then
                label = job.name
            end

            items[#items + 1] = {
                path = wt.path,
                name = name,
                label = label,
                root = is_root,
                branch = wt.branch,
                head = wt.head,
                detached = wt.detached,
                prunable = wt.prunable,
                managed = managed,
                current = current ~= nil and wt.path == current,
                locked = wt.locked,
                pid = pid,
                live = live,
                stale_lock = (wt.locked and not live) or false,
                job = job,
                status = status,
                text = table.concat({
                    name,
                    wt.branch or "",
                    job and job.name or "",
                    job and job.detail or "",
                }, " "),
                file = wt.path, -- lets snacks resolve a path for the item
            }
        end
    end

    table.sort(items, function(a, b)
        -- the root is an anchor, not a task: it stays in a fixed spot on top
        if a.root ~= b.root then
            return a.root == true
        end
        local oa, ob = STATUS[a.status].order, STATUS[b.status].order
        if oa ~= ob then
            return oa < ob
        end
        local ta = a.job and a.job.updated_at or 0
        local tb = b.job and b.job.updated_at or 0
        if ta ~= tb then
            return ta > tb
        end
        return a.label < b.label
    end)
    return items
end

--- Wipe listed file buffers living under `root` so a switch does not leave
--- stale buffers from the previous worktree behind.
---@param root string
local function wipe_buffers_under(root)
    local prefix = root:gsub("/*$", "") .. "/"
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
            local name = vim.api.nvim_buf_get_name(buf)
            if name ~= "" and vim.fs.normalize(name):sub(1, #prefix) == prefix then
                pcall(Snacks.bufdelete, { buf = buf, force = false })
            end
        end
    end
end

--- Switch the editor into `path`: drop old buffers, tcd, land in oil.
---@param path string
function M.switch(path)
    path = vim.fs.normalize(path)
    if not vim.uv.fs_stat(path) then
        Snacks.notify.error("Worktree is gone: " .. path)
        return
    end
    local old = git.toplevel()
    if old == path then
        Snacks.notify.info("Already in " .. vim.fn.fnamemodify(path, ":~"))
        return
    end
    if old then
        wipe_buffers_under(old)
    end

    if not pcall(vim.cmd.tcd, vim.fn.fnameescape(path)) then
        vim.cmd.cd(vim.fn.fnameescape(path))
    end

    local ok, oil = pcall(require, "oil")
    if ok then
        oil.open(path)
    else
        vim.cmd.edit(vim.fn.fnameescape(path))
    end
    Snacks.notify.info("Worktree: " .. vim.fn.fnamemodify(path, ":~"))
end

--- Open a Claude session in `item`'s worktree, resuming its previous
--- conversation when we know one.
---@param item ClaudeWorktree.Item|{path:string, job?:ClaudeWorktree.Job, live?:boolean}
function M.claude(item)
    local function start()
        local cmd = { M.config.claude_cmd }
        if item.job and item.job.session_id then
            vim.list_extend(cmd, { "--resume", item.job.session_id })
        end
        Snacks.terminal.open(
            cmd,
            vim.tbl_deep_extend("force", {
                cwd = item.path,
                auto_close = false,
                win = { title = " " .. vim.fn.fnamemodify(item.path, ":t") .. " ", title_pos = "center" },
            }, M.config.terminal)
        )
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

--- Review the worktree's work: switch into it, then diff it against the base ref.
---@param item ClaudeWorktree.Item
function M.diff(item)
    local root = M.root(item.path)
    local base = root and M.base(root) or "HEAD"
    M.switch(item.path)
    if pcall(require, "diffview") then
        vim.cmd("DiffviewOpen " .. base .. "...HEAD")
    else
        local ok, out = git.run({ "diff", base .. "...HEAD" }, item.path)
        if not ok or vim.trim(out) == "" then
            Snacks.notify.info("No changes against " .. base)
            return
        end
        vim.cmd("enew")
        vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(out, "\n"))
        vim.bo.filetype, vim.bo.buftype, vim.bo.modifiable = "diff", "nofile", false
    end
end

---@param name string
---@return string
local function sanitize(name)
    name = vim.trim(name):gsub("%s+", "-"):gsub("^/+", ""):gsub("/+$", "")
    return name
end

--- Create a Claude worktree the way Claude Code would, then switch into it.
---@param opts? {name?:string, launch?:boolean}
function M.create(opts)
    opts = opts or {}
    local root = M.root()
    if not root then
        Snacks.notify.error("Not inside a git repository")
        return
    end

    local function go(name)
        name = sanitize(name or "")
        if name == "" then
            return
        end
        local path = root .. "/" .. M.config.dir .. "/" .. name
        if vim.uv.fs_stat(path) then
            Snacks.notify.error("Already exists: " .. vim.fn.fnamemodify(path, ":~"))
            return
        end

        local branch = M.config.branch_prefix .. name
        local args
        if git.branch_exists(branch, root) then
            args = { "worktree", "add", path, branch }
        else
            args = { "worktree", "add", "--no-track", "-b", branch, path, M.base(root) }
        end

        local ok, _, err = git.run(args, root)
        if not ok then
            Snacks.notify.error("git worktree add failed:\n" .. err)
            return
        end

        stats.clear()
        M.switch(path)
        local launch = opts.launch
        if launch == nil then
            launch = M.config.launch_on_create
        end
        if launch then
            M.claude({ path = path })
        end
    end

    if opts.name then
        go(opts.name)
    else
        vim.ui.input({ prompt = "New Claude worktree name: " }, function(input)
            if input then
                go(input)
            end
        end)
    end
end

--- Remove a worktree (optionally its branch too), refusing while a session is live.
---@param item ClaudeWorktree.Item
---@param on_done? fun()
function M.delete(item, on_done)
    if item.root then
        Snacks.notify.warn("That is the main worktree, not a Claude one")
        return
    end
    if item.current then
        Snacks.notify.warn("Refusing to remove the worktree you are in")
        return
    end
    if item.live then
        Snacks.notify.warn(("A Claude session is still running here (pid %s)"):format(item.pid or "?"))
        return
    end

    local choices = { "Remove worktree", "Remove worktree + branch", "Cancel" }
    if not item.branch then
        choices = { "Remove worktree", "Cancel" }
    end

    vim.ui.select(choices, {
        prompt = "Remove " .. vim.fn.fnamemodify(item.path, ":~") .. "?",
    }, function(choice)
        if not choice or choice == "Cancel" then
            return
        end
        local drop_branch = choice == "Remove worktree + branch"

        local function finish()
            if drop_branch and item.branch then
                local bok, _, berr = git.run({ "branch", "-D", item.branch })
                if not bok then
                    Snacks.notify.warn("Worktree removed, branch kept:\n" .. berr)
                end
            end
            stats.cache[item.path] = nil
            Snacks.notify.info("Removed " .. item.label)
            if on_done then
                on_done()
            end
        end

        if item.stale_lock then
            git.run({ "worktree", "unlock", item.path }) -- left over from a dead session
        end

        local ok, _, err = git.run({ "worktree", "remove", item.path })
        if ok then
            finish()
            return
        end
        -- Usually: the worktree is dirty. Offer the force path with the reason shown.
        vim.ui.select({ "Force remove", "Cancel" }, { prompt = "git refused:\n" .. vim.trim(err) }, function(force)
            if force ~= "Force remove" then
                return
            end
            local fok, _, ferr = git.run({ "worktree", "remove", "--force", item.path })
            if not fok then
                Snacks.notify.error("Force remove failed:\n" .. ferr)
                return
            end
            finish()
        end)
    end)
end

--- Drop administrative files of worktrees whose directory is gone.
function M.prune()
    local ok, _, err = git.run({ "worktree", "prune" })
    if ok then
        stats.clear()
        Snacks.notify.info("Pruned stale worktrees")
    else
        Snacks.notify.error("git worktree prune failed:\n" .. err)
    end
end

return M
