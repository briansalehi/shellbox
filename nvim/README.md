# Neovim Configuration

This is my personal nvim configuration.

## Setup

Follow these steps to install the latest Neovim on the system:

### Clone

```sh
git clone https://github.com/neovim/neovim
```

### Dependencies

Neovim has its third-parties internally managed:

```sh
cmake -S neovim/cmake.deps -B neovim/.deps -G Ninja -D CMAKE_BUILD_TYPE=RelWithDebInfo -D CMAKE_INSTALL_PREFIX=/usr/local
cmake --build neovim/.deps --parallel $(nproc)
```

One of the externally required tools is `tree-sitter-cli` managed by npm on Ubuntu, and managed by dnf on Fedora:

```sh
// Ubuntu
npm install -g tree-sitter-cli

// Fedora
sudo dnf install tree-sitter-cli
```

### Build & Install

```sh
cmake -S neovim -B neovim/build -G Ninja -D CMAKE_BUILD_TYPE=RelWithDebInfo -D CMAKE_INSTALL_PREFIX=/usr/local
cmake --build neovim/build --parallel $(nproc)
sudo cmake --install neovim/build
```

### Per-machine step: build the fzf sorter

Run this once on every machine, after the first `nvim` start has installed the
plugins:

```sh
make -C ~/.local/share/nvim/site/pack/core/opt/telescope-fzf-native.nvim
```

`telescope-fzf-native` is a C library and `vim.pack` has no build step, so nvim
clones it without compiling `build/libfzf.so`. A `PackChanged` autocmd in
`lua/plugins/telescope.lua` runs `make` on install and update, but it can only fire
for changes that happen after it exists: a machine whose plugins were installed
earlier still needs the command above, once.

Nothing breaks without it. `load_extension('fzf')` is wrapped in `pcall`, so
telescope falls back to its own Lua sorter and prints the exact `make` command to
run at startup. If you never see that warning, the sorter is already built.

## Plugins

47 plugins managed by Neovim's built-in `vim.pack` (the list lives in `lua/plugins/init.lua`;
each plugin's setup lives in the matching module under `lua/plugins/`).

Two HTML pages in `docs/` cover the same ground in more detail: `docs/plugins.html` is
the full reference with every keymap, and `docs/changelog.html` is the dated log of
config changes. Open them in a browser. When a plugin is added or removed, update the
table below **and** `docs/plugins.html`; record the change in `docs/changelog.html`.

### Core / libraries

| Plugin | Purpose |
| --- | --- |
| `plenary.nvim` | Async/util library required by telescope, neogit, harpoon |
| `nvim-nio` | Async IO library required by nvim-dap-ui |
| `nvim-web-devicons` | Filetype icons for lualine, telescope, oil |

### Appearance

| Plugin | Purpose |
| --- | --- |
| `cyberdream.nvim` | Active colorscheme. No config |
| `neovim-ayu`, `vim-moonfly-colors` | Alternative colorschemes. ayu keeps its `setup()` overrides (`LineNr`, `WinSeparator`) for when it is selected. moonfly has no config |
| `lualine.nvim` | Statusline: mode, branch, diff, diagnostics, path, encoding, position |
| `nvim-notify` | Shows every `vim.notify` message as a popup that wraps long lines and fades out; errors stay until `\n` dismisses them. cmake-tools' own executor popups are off, since `lua/plugins/cmake.lua` reports those results itself. `:Notifications` lists past messages |
| `which-key.nvim` | Popup after 1s showing leader groups (`\f` find, `\m` cmake, `\d` debug, `\g` git, …) |

### Finding and moving around

| Plugin | Purpose |
| --- | --- |
| `telescope.nvim` + `telescope-fzf-native` | Fuzzy picker. `\ff` files, `\fg` grep, `\fG`/`\fF` grep/files in the whole project including ignored, `\fb` buffers (`<C-d>` closes one), `\fx` closes all other buffers, `\fk` keymaps. fzf-native is a C library, so a `PackChanged` hook runs `make` for it on install and update |
| `telescope-ui-select` | Routes every `vim.ui.select` through telescope, so long prompts get a fuzzy filter instead of a numbered cmdline list. No keymap of its own |
| `harpoon` (v2) | Pin files with `\ha`, jump to the first four with `\1`–`\4`. `\hh` opens the list as a buffer: `dd` unpins a line and `:w` saves, while `q` / `<Esc>` discard the edits. Faster than a picker for the files in flight |
| `flash.nvim` | Jump anywhere on screen by typing a label (`\s`), or select treesitter nodes (`\S`) |
| `oil.nvim` | File manager as an editable buffer (`-` or `\e`) — rename/delete by editing lines, `\ea` applies changes |
| `vim-lastplace` | Restores cursor to where the file was left |
| `auto-session` | Per-directory session save/restore (skips `~` and `/`) |
| `undotree` | Visual undo history, `\U` |

### Editing

| Plugin | Purpose |
| --- | --- |
| `nvim-cmp` + `cmp-nvim-lsp` | Completion, manual trigger only (`autocomplete = false`, `<C-Space>` / `<C-p>`) |
| `LuaSnip` + `cmp_luasnip` + `friendly-snippets` | Snippet engine and community snippet pack |
| `nvim-surround` | Add/change/delete surrounding quotes and brackets (`ys`, `cs`, `ds`, `yss` for a line, `S` in visual mode) |
| `vim-illuminate` | Faintly highlights other occurrences of the symbol under the cursor. lsp (clangd) then regex — the treesitter provider needs nvim-treesitter master. `<A-n>` / `<A-p>` jump between them, `<A-i>` selects one |
| `mini.ai` | Smarter text objects (`ci(`, `va,`) across lines and treesitter nodes |
| `nvim-treesitter` | Syntax/indent parsing for c, cpp, lua, cmake, python, rust, and PostgreSQL in `.pgsql` files |
| `nvim-treesitter-context` | Pins the enclosing function/loop to the top of the window while scrolling. Capped at 3 lines, off in windows under 20 rows. `[c` jumps to the context line (falls through to the builtin in diff mode) |
| `conform.nvim` | Formatting via uncrustify for C/C++, `\uf` |
| `vim-maximizer` | Zoom one split to full screen, `<F3>`. No config |
| `scratchmath` | Typeset Typst and LaTeX math preview (rendered by a Node process, no `typst` binary needed) next to a small input pane. `typst` and `tex` buffers pick their own language, anything else starts in Typst, and `<Tab>` in normal mode in the input pane switches. `\to` toggles the empty panes, `\tm{motion}` renders a motion (`\tmap`, `\tmiw`), `\tt` the current line, `\tm` in visual mode the selection. `:ScratchMath [open\|close\|toggle\|install\|typst\|latex]`. Needs `node` and `npm` (it installs its own dependencies on first open) and, in tmux, `allow-passthrough` |
| `flashback.nvim` | Practice Flashback cards in a floating window, installed from GitHub at its newest version tag. `\wb` begins a practice, `\wn` records the card as read and shows the next, `\wc` records it and stops, `\wt` hides the card or brings it back, `\ws` stops, `\wo` opens the card in the browser, `\wl` / `\wL` sign in / out. The statusline describes the card while it has focus |
| `bullets.vim`, `vim-livedown` | Markdown list auto-numbering, live browser preview. No config |

### C/C++ workflow

| Plugin | Purpose |
| --- | --- |
| `cmake-tools.nvim` | Configure, build, run, test, presets, kits, build types — all on `\m*`. `\mi` installs and `\mI` installs to a prefix you enter. `\mM` opens the ESP-IDF serial monitor in a terminal at the project root, since the quickfix panel has no TTY for it, and `\ms` stops it. Cache options are not its job, so `\mv` (and `\mV` for advanced ones) lists `cmake -LH`, stages edits into the generate options `\mc` shows, and reconfigures once |
| `overseer.nvim` + `toggleterm.nvim` | Task runner and terminal that cmake-tools drives for its build/run panels |
| `clangd_extensions.nvim` | Inlay hints, AST view, source/header switch, type hierarchy, plus `\li` / `\lI` code actions |
| `nvim-dap` + `nvim-dap-ui` | Debugger on `\d*`. `plugins.cmake` must load first — dap re-registers cmake-tools' debug function |
| `nvim-dap-virtual-text` | Variable values shown at end of line while stepping, changed ones highlighted |
| `trouble.nvim` | Diagnostics, references, and symbols in a navigable list (`\x*`) |
| `todo-comments.nvim` | Highlights TODO/FIXME/HACK. `\xt` lists them in trouble, `]t` / `[t` jump |
| `nvim-bqf` | Preview pane in the native quickfix window, so `\mb` build errors and `grr` references can be read in context while scrolling the list |

### Git

| Plugin | Purpose |
| --- | --- |
| `neogit` | Magit-style git UI, `\gg` |
| `diffview.nvim` | Side-by-side diffs and file history, `\gd` / `\gh` |
| `gitsigns.nvim` | Live `+`/`~`/`-` markers for uncommitted lines. `]h` / `[h` walk hunks, `\gs` / `\gr` stage or reset one, `\gv` preview, `\gb` blame the line |

## Valgrind

Valgrind is not a plugin either. `lua/valgrind.lua` runs it, parses its report
and fills the quickfix list; `lua/plugins/valgrind.lua` holds the options and the
keymaps. It takes the binary, its arguments and its working directory straight
from cmake-tools' launch target, so there is nothing to configure per project —
pick a target with `\mL` and run.

Valgrind's own text report is the single artifact: it is what `\vr` shows
verbatim and what the quickfix is built from, so the thing read and the thing
parsed are the same bytes. Only one form can be produced per run — `--xml=yes`
*replaces* the text rather than duplicating it, and a `--log-file` given
alongside comes back empty — and the text is the one worth having, because it is
the format every tutorial and CI log speaks.

Three flags make it unambiguous: `--error-markers` has valgrind bracket each
error itself, `--fullpath-after=` gives absolute paths so the quickfix can
navigate, and `--log-file` keeps the report out of the program's own output.
After the `==pid==` marker the indent carries the structure — four spaces for a
frame, two for a secondary description, one for the message.

This is not vim's `errorformat`, which cannot do the job: a leak's top frame is
always valgrind's own `vg_replace_malloc.c`, and errorformat has no way to walk
down to the frame that is actually yours. Parsing the report here does, which is
what puts a leak on the line that allocated it. The error kind, which the text
states only in prose, comes from a table taken out of memcheck's `mc_errors.c`,
where the kind and its wording are printed from the same switch.

`\v` is a namespace per valgrind tool, so the rest have somewhere to go:
`\vm` memcheck, `\vh` helgrind, `\vd` drd, `\vc` callgrind, `\vg` cachegrind,
`\va` massif, `\vt` dhat. Only memcheck is wired up. `\vs` stops whichever tool
is running, `\vp` / `\vr` read whichever one ran last and `\vx` closes what they
opened, so those four sit at the top level. Helgrind and DRD emit the
report shape, so the filter, stack and suppression functions already take
the tool as an argument and will serve them unchanged.

| Keymap | Action |
| --- | --- |
| `\vmm` | Run memcheck on the launch target, errors into the quickfix list |
| `\vmb` | Build first, then run — valgrind never builds, so on its own it happily measures a stale binary |
| `\vml` | Run showing every leak kind, reachable and indirect included |
| `\vmo` | Toggle `--track-origins`, which says where an uninitialised value came from. Off by default: it halves memcheck's speed and costs at least 100MB |
| `\vmf` | Filter the list down to one error kind, or back to all |
| `\vmt` | Full stack of the error under the cursor: every frame, plus the allocation site and the origin stack under their own headings |
| `\vms` / `\vmS` | Append valgrind's generated suppression for this error, or for every error listed, to `valgrind.supp` |
| `\vs` | Stop the run in flight |
| `\vp` | Focus the output pane |
| `\vr` | Valgrind's own report, as it printed it |
| `\vx` | Close the windows valgrind opened |

The output pane opens on every run, as a 33% bottom split, and focus stays on the code, so starting a run does not interrupt
what is being edited. `\vp` focuses it later. The program's output is streamed
into it as it arrives and follows the tail unless you have scrolled back. The
stack view and the raw report open the same size. This matters for a target that never exits on its own — a
server, say: valgrind reports nothing until the process ends, so without live
output such a run looks like it has done nothing at all. The way to use one is to
start it, exercise it, then `\vs`.

Valgrind runs 20-50x slower than native, so a run is long enough to want calling
off: `\vs` sends it SIGTERM, which valgrind treats as a normal shutdown — it
writes a complete report on the way out, so the errors found so far still reach
the quickfix list, titled `(stopped)`. A second run will not start over the top of
one already going, and a run still in flight is stopped when nvim quits rather
than left holding the target process open.

Each view owns one window. Pressing `\vp`, `\vr` or `\vmt` again focuses the
window it is already in rather than stacking another copy — `\vmt` on a second
error replaces the stack on screen, and `\vr` re-reads the report so a run still
going shows what it has written since.

`\vx` clears the workspace in one key: the output, the stack view, the raw report
and the quickfix window, but only when valgrind is what filled the quickfix — a
list from anywhere else is left alone. It closes the quickfix *window* and not the
list, so `\qo` brings the same errors back, and it keeps the output buffer so
`\vp` reopens the same scrollback rather than an empty pane.

Errors land in the quickfix list rather than a window of their own, so `\xq`
opens them in trouble and nvim-bqf previews each one in place. Still-reachable
blocks are marked `W` rather than `E`, since they are reported for information.
Suppressions are generated with `--gen-suppressions=all`; the `yes` form stops
and reads a confirmation from stdin for every error, which no editor job can
answer.

Saved logs get the `valgrind` filetype from a small autocmd on `*.valgrind` and
`valgrind*.log` — nvim ships `syntax/valgrind.vim` but no ftdetect for it.

## Agents

Coding agents are not a plugin. `lua/agents.lua` runs them as plain
`jobstart(argv, { term = true })` terminals in a right split 15% of the screen
width (or a 50% bottom split with `orientation = 'horizontal'`), keyed by
**(agent, git root)** so several agents stay alive side by side in the same
repository. `lua/plugins/agents.lua` holds the agent table and the keymaps; adding
one is a new entry plus a `map(...)` line.

Keys are family-first: `\a` → family (`c` claude, `o` opencode, `u` cursor,
`g` antigravity) →
action, with the same action letters in every family: `l` launch, `p` model picker,
`r` review, `t` tutor, `c` continue. `\ac` / `\ao` / `\au` / `\ag` are which-key groups only. Modifier toggles
(continue / verbose / yolo) are per family and only exist where that CLI supports
them; they compose into the next launch, including one started from `\ap`. Every
toggle switches off once a launch has used it. A toggle
that is on does not reach a running session: the launch key says the flags were
ignored and the toggle stays on. Notify reports on/off.

| Keymap | Action |
| --- | --- |
| `\acl` | claude on its default model from `settings.json` |
| `\acp` | claude model picker |
| `\act` | claude tutor: offers existing plans to continue or asks for your goal, writes a plan to `tutorials/`, then guides you step by step on save (model picker), then show / hide |
| `\acr` | claude reviewer: pair programming on save, on / off |
| `\acc` / `\acv` / `\acy` | claude continue / verbose / yolo toggles |
| `\aol` | opencode bare |
| `\aop` | opencode model picker |
| `\aot` | opencode tutor, as `\act` |
| `\aor` | opencode reviewer, as `\acr` |
| `\aoc` | opencode continue toggle |
| `\aul` | cursor bare |
| `\aup` | cursor model picker |
| `\aur` | cursor reviewer, not available yet |
| `\auc` / `\auy` | cursor continue / yolo toggles |
| `\agl` | antigravity on its default model |
| `\agp` | antigravity model picker |
| `\agt` | antigravity tutor, as `\act` |
| `\agr` | antigravity reviewer, as `\acr` |
| `\agc` / `\agy` | antigravity continue / yolo toggles |
| `\ap` | pick or focus a running agent |
| `\ah` | hide (agent terminal buffer only) |
| `\as` | pager on / off: at the end of a claude or antigravity turn, show a final reply taller than the window from its top, in normal mode |
| `<M-r>` | redraw the terminal (`<C-l>` is not free: `<C-h/j/k/l>` leave the window); antigravity is redrawn by a resize, because `Ctrl+L` clears its conversation |
| `<M-h/j/k/l>` | leave the terminal like `<C-h/j/k/l>`, but the agent window keeps scrolling with new output |

The pager (`\as`, on by default, off with `pager = false` in `agents.setup`) keeps a
long reply readable in a narrow window. When a claude, reviewer or tutor turn ends,
claude's `Stop` hook reports it through `scripts/agent-state.lua`, and each window
of that agent that is following the output switches to normal mode with the top of
the final reply at its top: the last `●` line after the line echoing your prompt
(`❯ ...`), or that prompt line when the turn wrote no reply. Tool calls start with
`●` too, but they all come before the final reply. A window that already shows the
top of the reply, or one you scrolled back in, stays as it is. Scroll the reply as
usual and press `i` to type again. The view moves only at the end of a turn,
because claude can redraw its whole screen while it streams and leave stale copies
in the scrollback. Opencode keeps no scrollback in the buffer, so it has no pager.

The three antigravity agents have the pager too, through agy's `Stop` hook and
`scripts/agy-agent-state.lua`. Agy does not mark where a reply starts, so the top is the
first text after the last tool call (`●`) or thought (`▸`) of the turn, or the line
echoing your prompt (`> ...`) when the turn had neither. Plain antigravity gets the
hook from a temporary directory passed with `--add-dir`, like the tutor and reviewer below.

Model pickers are per-agent, because each agent takes a system prompt through
different flags and must never be offered each other's models. Claude lists its
aliases (`fable`, `opus`, `sonnet`, `haiku`) and launches `--model <name>`. A model
with a `~/.config/models/claude/<name>.md` file is marked `[prompt]` and also gets
`--append-system-prompt-file <path>`, and a file named after any other model adds
that model to the list. Every claude launch adds
`--remote-control`, so those sessions can be followed from another device; the
reviewer does not. The reviewer behind `\acr` is a
separate agent rather than a claude variant, so a review and a working session stay
alive side by side in one repository. It adds
`--disallowedTools Edit Write NotebookEdit Agent`, which also keeps it from
delegating an edit to a subagent, and a prompt forbidding writes through Bash and
installing, deploying, or publishing targets. Building and testing stay allowed.
It reuses the claude family's continue/verbose toggles but never takes yolo, and
starting it from `\ap` asks for the goal and turns on save forwarding, as `\acr`
does. For the tutor, `\ap` does what `\act` does. The
prompt asks for proposals as fenced `diff` blocks with `---`/`+++` headers and
`@@` hunk lines, so each one says where it lands. Because claude refuses `--append-system-prompt` together with
`--append-system-prompt-file`, it inlines the picked model's prompt file, if it has one, and
appends the review rules to that text. Opencode lists what
`opencode models` reports (it takes a few seconds, so it is read once per session, in the background from startup, as `uxg-work models` is), except
for the ollama models, which come from `ollama list` on every launch and are
declared to opencode in `OPENCODE_CONFIG_CONTENT`. The
opencode TUI ignores `--model` and `--agent`, so the picked model goes in as
`model` in `OPENCODE_CONFIG_CONTENT`, which the TUI's own server reads at
start. Opencode has no prompt-file flag, so a
prompt reaches it only as an agent definition in `~/.config/opencode/agent/*.md`
whose frontmatter `model:` names that model. Such a model is shown as
`ollama/qwen3:8b  [name]` and launched with `default_agent` set to `<name>` as well.
Opencode reopens every session it had open as a tab, so these launches also set
`OPENCODE_CLI_CONFIG_CONTENT` to `{"tabs":{"mode":"off"}}`. A single `ctrl+c`
then quits opencode and closes the window. Cursor lists
what `cursor-agent --list-models` reports (cached the same way, and it exits
non-zero until `cursor-agent login` has run) and launches `--model <name>` with
nothing else: cursor takes its instructions from `.cursor/rules` and `AGENTS.md`,
so it has no prompt flag to pair with a model. Antigravity (`agy`) is the same: it
lists what `agy models` reports, read in the background from startup like opencode's,
and launches `--model <name>` with nothing else. The listing and each launch read `GEMINI_API_KEY`
from the secret store with `secret-tool`, as the `agy` function in `bash/bashrc`
does, because nvim starts the binary without a shell and never sees that function.

The opencode picker also lists what `uxg-work models` reports, marked `[uxg-work]`.
`uxg-work` is the company's build of opencode, from the `uxg-work-cli` package, and
its Microsoft sign-in works only inside it, so picking such a model starts
`uxg-work` in place of `opencode`. It is still the `opencode` session of that
repository. Signed out, the list is empty.

The tutor and reviewer pickers list these models too. There `uxg-work` runs with
`--standalone`, because its background service never sees the environment of a
launch, and takes the roles through `UXG_WORK_CONFIG_CONTENT`. It reports its state
through the plugin package `scripts/uxg-agent-state`, since its plugin API differs
from opencode's. Both roles also deny `execute`, the tool that reaches the MCP
servers it ships (GitLab, Atlassian, browser, desktop control). Its private server
can take a while to start.

`\acr` turns on pair programming on save for this repository
(`lua/agent-saves.lua`). If the reviewer is not running, it asks for your goal,
then starts it in the background and leaves you in your buffer. The goal is
appended to its system prompt, so no turn runs before your first save; an empty
goal reviews without one and `<Esc>` starts nothing. To change the goal, restart
the session. Nothing polls: a `:w` is sent at once and opens a 2-second window,
and saves inside it go together as one message when it closes, so a burst of saves
costs at most one message every 2 seconds. A save with no change sends nothing. The reviewer comments only and proposes edits as diff hunks. Each reply starts with
a verdict: `looks good`, `looks good, notice: …` or `needs work: …`. A notice, which
the tutor gives too, flags changes that contradict each other, go against current
best practice or work against the goal, with best practice ranked above the goal.
A bare `looks good` stays quiet; if its window is hidden, anything else raises a
notification with the verdict line. Its role is in its system prompt, as the tutor's is, so
saves send only the diff. The message is typed into its terminal, and an Enter landing
on a permission prompt could answer it, so claude hooks passed through `--settings`
report its state via `scripts/agent-state.lua`, and saves are held while it is
working or while you are typing in its terminal. An unsent draft left in its prompt
is submitted together with the next message, because nvim cannot see it. A turn you
interrupt ends without claude's Stop hook, so saves stay held until its idle
notification arrives, about a minute later, or until your next prompt finishes.
Cursor has no reviewer or tutor yet, so `\aur` only says so.

`\act` starts the tutor, for when you do not know how to do something yet but
want to write it yourself; the reviewer is for when you know how and want a second
pair of eyes. The tutor is a separate `tutor` agent with the reviewer's read-only
rules plus a tutor prompt. `\act` asks for your goal and sends it as the tutor's
first message (`<Esc>` starts nothing, an empty goal starts it without one). When
`tutorials/` already holds plans, `\act` first lists them, each with its title and
ticked steps, next to `New goal...`: choosing a plan continues it without stating the
goal again. It keeps a Progress section in the plan and ticks each step as it is done, so
a later session, or another agent, resumes from the file alone. It
first reads every plan already in `tutorials/`. A plan that matches the goal is
resumed at its first undone step, and one that is close but different makes it ask
whether to use that plan, update it, or write a new one. Otherwise it
plans the goal as very small, detailed steps and writes the plan to
`tutorials/<name>.md` in the repository, then replies with the plan and only the
first step. Each step says why it is needed, what it changes and where, and how the
new code works, with a diff for you to type. That file is the only one it may
write: unlike the reviewer it keeps `Edit` and `Write`, runs with
`--permission-mode default`, and its `--settings` allow `Edit(./tutorials/**)`, so
the plan goes through and any other write asks you first. When the plan changes it
updates the file.
Every save goes to it the same way as to the reviewer, for as long as the session
lives, with no toggle. It checks each save line by line against the current step before
deciding, ends its reply with `Step N done` or `Step N: <what is wrong>`, stays on a
step until it is right, then gives the next one, and says `Goal done` after the last.
A save that comes before any goal makes it read what it needs, say what it guessed,
and carry on tutoring toward that guess without waiting for you. With its window hidden, the
last line of each reply, its verdict, raises a notification. `\act` opens it focused, so its
reply gives you step 1 before you write. Once it runs, `\act` shows or hides it.

`\aot` and `\aor` are the same tutor and reviewer on opencode, as the agents
`oc-tutor` and `oc-reviewer`, through opencode's model picker. They set
`OPENCODE_CONFIG_CONTENT`, which opencode merges over the user's config for that
launch only, to add two agents, `tutor` and `reviewer` (made the session's
`default_agent`), and the plugin
`scripts/agent-state.ts`. So nothing is installed under `~/.config/opencode` and
other opencode sessions never load them. The agents deny `edit`, which covers every
file-writing tool, and `task`, ask before each `bash` command, and carry the same
read-only and role prompts as claude's. The tutor instead allows `edit` under
`tutorials/**` and asks for any other edit, since JSON keys carry no order and a
`*` deny matched last would also block the plan. Its goal goes in as `--prompt`. With an ollama model the tutor also sets `think: true` on that model, which
overrides a config that turns thinking off, such as `qwen3:8b` in
`~/.config/opencode/opencode.jsonc`. Hosted models do not get it, because they reject
an argument they do not know. An opencode agent's prompt replaces
opencode's default prompt rather than adding to it, and a model-paired prompt from
`~/.config/opencode/agent` is not used. The plugin reports `start`, `busy`, `stop`
with the last reply, and `compact` through `scripts/agent-state.lua`, as claude's
hooks do. An interrupted opencode turn goes idle at once, so it does not hold saves.

`\agt` and `\agr` are the tutor and reviewer on antigravity, as the agents `agy-tutor`
and `agy-reviewer`, through antigravity's model picker. Each launch writes a custom
agent with the role's prompt, and its hooks, to a temporary directory that agy gets
with `--add-dir`, so nothing is installed and other agy sessions never see them. The
agent file lists the only tools they have: the reviewer has none that edit files, and
the tutor adds `edit_file` and `write_file`. Both run with `--dangerously-skip-permissions`
to auto-approve all tool calls unconditionally (relying on the read-only system prompt).
`scripts/agy-agent-state.lua` reports their state: agy has no hook that runs
before the first prompt or after an interrupted turn, so a command on its status line
says when the session is ready for a save.

Opening or toggling an agent lands in insert mode, but nothing re-enters insert on
`WinEnter`, so leaving with `<C-\><C-n>` and switching windows keeps the scrollback
position. `<C-h/j/k/l>` leave the terminal with the view frozen where it is, while
`<M-h/j/k/l>` first move to the last line, so the unfocused window follows the output.

Opencode is a full-screen app on the terminal's alternate screen, so its buffer
holds only the visible screen and no scrollback. In its normal mode the usual scroll
keys are sent to opencode as its own message-scrolling keys, so it scrolls its own
history: `j`/`k` and `<C-e>`/`<C-y>` a line, `<C-d>`/`<C-u>` half a page,
`<C-f>`/`<C-b>` a page, `gg`/`G` the first and last message, and the mouse wheel
three lines. Visual select, yank and `/` work only on what is on screen. For the whole transcript, opencode's
export (`ctrl+x x`) and prompt editor (`ctrl+x e`) run `$VISUAL`, which the agent
sets to `scripts/remote-edit.lua`: the file opens in a new tab of this nvim, and
opencode resumes once that buffer is closed.
