# claude-worktree.nvim

Arbeiten mit den Worktrees, die Claude Code unter `.claude/worktrees/` anlegt —
ohne das Terminal zu wechseln.

Ein Picker über alle Claude-Worktrees des aktuellen Repos, sortiert nach
"was will was von mir": Sessions, die auf eine Antwort warten, stehen oben.

```
  ○ core (root)                             master
▸ ▲ Draft: chore: strictNullChecks [PLT-21] chore/NR-11697/strictNullChe…  +41  -535  *9  Kann weg falls es nicht …
  ● feat(payroll): Monatsabschluss [NR-8445] worktree-monthly-close-recor… +18   -16      running tests
  ✓ chore: strictFunctionTypes [PLT-19]     chore/NR-11698/strict-functi…  +23   -16      MR #9591: 3 CI failures …
  ○ NR-hours-threshold-weekly-daily         worktree-NR-hours-threshold-…       -28  *7
```

In der Namensspalte steht der **Name der Session**, nicht der des Verzeichnisses
— also genau das, worauf du die Session in Claude Code umbenannt hast (z. B. den
MR-Titel). Worktrees ohne laufende oder vergangene Session behalten ihren
Verzeichnisnamen, wie `NR-hours-threshold-weekly-daily` oben. Beides ist
durchsuchbar, und die Preview zeigt immer beide Namen.

Der Haupt-Worktree steht immer als erste Zeile in der Liste — er ist das Ziel,
in das alles zurückgemergt wird, und eine Session, die ihren Worktree wieder
verlässt, meldet ihren Status von dort. Alles darunter ist nach Status
sortiert.

| Spalte | Bedeutung |
| --- | --- |
| Name | Name der Session, sonst des Verzeichnisses (`label = "worktree"` dreht das um) |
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
| `<leader>gt` | ins tmux-Window mit Claude springen (nutzt das aktuelle Verzeichnis) |

Im Picker:

| Key | Aktion |
| --- | --- |
| `<CR>` | in den Worktree wechseln (`tcd` + oil) |
| `<a-v>` | Diff gegen den Base-Ref ansehen (diffview) |
| `<a-c>` | Claude-Session dort öffnen / mit `--resume` fortsetzen |
| `<a-n>` | neuer Worktree |
| `<a-t>` | ins tmux-Window springen, in dem Claude für dieses Repo läuft |
| `<a-s>` | diese Session in einem neuen tmux-Window öffnen (`--resume`) |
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
    label = "session",           -- Namensspalte: "session" (Fallback Verzeichnis) oder "worktree"
    base_ref = nil,              -- nil: liest `worktree.baseRef` aus Claudes settings.json
    launch_on_create = true,     -- nach dem Anlegen direkt eine Session starten
    claude_cmd = "claude",
    terminal = { win = { position = "float", width = 0.9, height = 0.9, border = "rounded" } },
    include_other = false,       -- zusätzlich handgemachte Worktrees listen (Root ist immer dabei)
})
```

## tmux

Bei einer tmux-Session pro Repo mit einem eigenen Claude-Window bringt dich
`<a-t>` (im Picker) bzw. `<leader>gt` (aus dem aktuellen Verzeichnis, also auch
direkt aus oil) dorthin.

Gesucht wird nicht nach einem festen Window-Index, sondern nach einem Pane, in
dem tatsächlich `claude` läuft und dessen cwd im Repo liegt; der Window-Name ist
nur der Fallback. Beides muss **im Repo** liegen — eine tmux-Session kann Panes
mehrerer Repos enthalten, und dann gehört ihr „claude"-Window dem falschen. Im
Zweifel findet das Plugin lieber nichts und bietet an, ein Window anzulegen.

Was nicht geht: die *bestimmte* Session im schon laufenden Claude-TUI
auswählen. Das TUI verwaltet seine Job-Liste selbst und es gibt keinen
CLI-Einstiegspunkt dafür — `<a-t>` bringt dich ans Window, die Session wählst du
dort. Wenn du deterministisch in genau einer Unterhaltung landen willst, nimm
`<a-s>`: das öffnet ein neues tmux-Window mit `claude --resume <sessionId>` im
Worktree.

```lua
tmux = {
    cmd = "tmux",
    process = "claude",  -- pane_current_command, das ein laufendes Claude erkennt
    window = "claude",   -- Window-Name als Fallback und für neue Windows
},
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
