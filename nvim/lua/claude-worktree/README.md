# claude-worktree.nvim

Arbeiten mit den Worktrees, die Claude Code unter `.claude/worktrees/` anlegt —
ohne das Terminal zu wechseln.

Ein Picker über alle Claude-Worktrees des aktuellen Repos, sortiert nach
"was will was von mir": Sessions, die auf eine Antwort warten, stehen oben.

```
  ○ core (root)               master
▸ ▲ diagnose-weekly-overtime  worktree-diagnose-weekly    -4    *2  mach das selbst, ich brauch den Fix schnell
  ● refactor-invoices         worktree-refactor-invoices  +7   -12  running tests
  ✓ resolve-zod-merge         redo-zod-merge              +3   -42  Resolved both merge conflicts in …
  ○ NR-hours-threshold        worktree-NR-hours           -20   *7
```

Der Haupt-Worktree steht immer als erste Zeile in der Liste — er ist das Ziel,
in das alles zurückgemergt wird, und eine Session, die ihren Worktree wieder
verlässt, meldet ihren Status von dort. Alles darunter ist nach Status
sortiert.

| Spalte | Bedeutung |
| --- | --- |
| `(root)` | der Haupt-Worktree, immer sichtbar, immer oben |
| `▸` | der Worktree, in dem Neovim gerade steht |
| `▲` | Session ist **blocked** — wartet auf dich |
| `●` | Session arbeitet gerade |
| `◉` | Session läuft, aber ohne Job-Eintrag |
| `✓` / `■` / `○` | fertig / gestoppt / keine Session |
| `+n` / `-n` | Commits ahead / behind gegenüber dem Base-Ref |
| `*n` | uncommittete Änderungen |

## Keymaps

Werden beim Start gesetzt, aber **nie** über bestehende Mappings geschrieben.
Mit `vim.g.claude_worktree_no_default_keymaps = true` komplett abschalten.

| Key | Aktion |
| --- | --- |
| `<leader>gc` | Picker öffnen |
| `<leader>gC` | neuen Claude-Worktree anlegen |
| `<leader>ga` | direkt in die Session springen, die auf dich wartet |

Im Picker:

| Key | Aktion |
| --- | --- |
| `<CR>` | in den Worktree wechseln (`tcd` + oil) |
| `<a-v>` | Diff gegen den Base-Ref ansehen (diffview) |
| `<a-c>` | Claude-Session dort öffnen / mit `--resume` fortsetzen |
| `<a-n>` | neuer Worktree |
| `<a-x>` | Worktree entfernen (optional samt Branch) |
| `<a-o>` | zusätzlich handgemachte Worktrees anzeigen |

## Commands

```
:ClaudeWorktree            " Picker (default)
:ClaudeWorktree new NAME   " anlegen, ohne Prompt
:ClaudeWorktree waiting    " zur blockierten Session
:ClaudeWorktree prune
```

## Konfiguration

`setup()` ist optional — ohne Aufruf gelten diese Defaults:

```lua
require("claude-worktree").setup({
    dir = ".claude/worktrees",   -- wo Claude Code seine Worktrees ablegt
    branch_prefix = "worktree-", -- Branchname = prefix .. name
    base_ref = nil,              -- nil: liest `worktree.baseRef` aus Claudes settings.json
    launch_on_create = true,     -- nach dem Anlegen direkt eine Session starten
    claude_cmd = "claude",
    terminal = { win = { position = "float", width = 0.9, height = 0.9, border = "rounded" } },
    include_other = false,       -- zusätzlich handgemachte Worktrees listen (Root ist immer dabei)
})
```

## Wie der Status zustande kommt

Zwei Quellen, beide von Claude Code selbst geschrieben:

* **Das git-Lockfile.** `EnterWorktree` sperrt den Worktree mit dem Grund
  `claude session <name> (pid 1234 start …)`. Daraus kommen PID und die
  Unterscheidung zwischen laufender Session und liegengebliebenem Lock.
* **`~/.claude/jobs/<id>/state.json`.** Liefert `state` (`working` / `blocked` /
  `done` / `stopped`), eine `detail`-Zeile, den ursprünglichen Prompt und die
  `sessionId` für `claude --resume`.

Ein Job wird über `linkScanPath` einem Worktree zugeordnet, nicht über `cwd`:
eine Session, die `EnterWorktree` aufgerufen hat, behält in `cwd` das
Verzeichnis, in dem sie gestartet wurde.

## Abhängigkeiten

`snacks.nvim` (Picker, Notifier, Terminal) wird gebraucht. `diffview.nvim` und
`oil.nvim` werden benutzt, wenn vorhanden — sonst gibt es einen Fallback.

Das Plugin ist eigenständig: `lua/claude-worktree/` und
`plugin/claude-worktree.lua` lassen sich unverändert in ein eigenes Repo
kopieren.
