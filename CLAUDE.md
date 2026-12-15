# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Shellbox is a personal dotfiles + shell-utilities repo (Fedora-oriented, but scripts detect
distro/OS at runtime). It has **three deployment mechanisms** — knowing which one a given
directory uses is the key to working here:

1. **`make`-installed** (`scripts/`, `aliases/`, `services/` + `systemd/`) — copied into place.
2. **Symlink-deployed** (`bash/`, `nvim/`, `tmux/`, `mutt/`, `msmtp/`, `ssh/`, `llvm/`, `gnupg/`,
   `git/`, `bat/`, `models/`, `opencode/`, `kitty/`) — the
   home-directory config path is a symlink back into this repo, so **editing a file here edits
   the live config directly**. E.g. `~/.bashrc → bash/bashrc`, `~/.config/nvim → nvim/`,
   `~/.tmux.conf → tmux/tmux.conf`, `~/.gnupg/gpg-agent.conf → gnupg/gpg-agent.conf` (only that
   file is linked, the rest of `~/.gnupg` holds keys and stays out of the repo; run
   `gpgconf --reload gpg-agent` after editing it; likewise only `opencode.jsonc`, `tui.json` and
   `tui-plugins/` are linked into `~/.config/opencode`, which holds installed packages). `make <dir>` (or `make configs` for all) creates
   the links once, from the `config_<dir> := <repo path>:<path under $HOME>` table in the
   `Makefile`. It replaces an existing file or symlink and refuses to replace a real directory.
   After that, changes take effect on next shell/app start. A new config needs one `config_<dir>`
   line, which the `configs` list picks up automatically.
3. **`skills/`** — both: `make <skill>` symlinks `skills/<name>` to
   `~/.claude/skills/<name>`, and after that one-time step edits here are live. Deployed with a
   symlink rather than a copy on purpose, so a skill can be edited while it is in use.

## Commands

- `make` (or `make help`) — list all installable targets (generated dynamically from the
  contents of `scripts/`, `aliases/`, `services/`, `skills/` and the `config_*` table), grouped by
  type.
- `make all` — install every script, alias, service and skill. It deliberately leaves out configs,
  so it never replaces `~/.bashrc` or other live configs.
- `make scripts`, `make aliases`, `make services`, `make skills`, `make configs` — install one
  whole group.
- `make <name>` — install a single script/alias/service by filename, or a skill by directory
  name, or link a config by directory name (e.g. `make clip`, `make task`,
  `make ninja-maintenance`, `make speedport`, `make bash`).
- `make test` — **the only lint/test**: runs `shellcheck` over `scripts/*`, `aliases/*`,
  `services/*`. Run this after editing any shell file.

Install destinations: skills → symlinked into `~/.claude/skills/`; scripts → `/usr/local/bin`;
aliases → `~/.bash_tools/` (sourced by a
`for tool in ~/.bash_tools/*; do source $tool; done` loop in `bashrc`); services → `/usr/local/bin`
plus their paired `systemd/<name>.service` + `.timer` → `/usr/lib/systemd/system/`.

Adding a new script/alias/service requires **no Makefile edit** — the wildcard target list picks
up any new file in those directories automatically. A new `service` must ship a matching
`<name>.service` and `<name>.timer` in `systemd/`.

## Directory roles & conventions

- **`aliases/`** — each file defines a single bash *function* (filename = function name), meant to
  be sourced, not executed. Style is heavy on `awk`/`sed`/parameter-expansion; see
  `aliases/latest_version_of` for the house style.
- **`scripts/`** — standalone executables installed onto `PATH` (e.g. the `genesis*` Library Genesis
  downloaders, `clip`, `zget`, `package-version-manager`).
- **`services/` + `systemd/`** — self-contained "maintenance" scripts that **build a dev tool from
  source and keep it at the latest upstream release** (`clang`, `cmake`, `gcc`, `ninja`, `node`,
  `doxygen`, `plantuml`). Each: reads `PREFIX_PATH` (default `/usr/local`), clones/pulls into
  `$PREFIX_PATH/src`, checks out the newest matching tag, and bootstraps/builds/installs. They
  share a common idiom — ANSI color helpers (`error`/`notice`/`success`/`code`) and a
  `window_stream` function that renders a fixed-height scrolling progress pane. The `.service` is
  `Type=oneshot`; the `.timer` runs `OnCalendar=Daily Persistent=true`.
- **`nvim/`** — `init.lua` just `require`s three modules under `nvim/lua/`: `options`, `plugins`,
  `lsp`. Plugins use Neovim's **native package manager** (`nvim/nvim-pack-lock.json`, plugins under
  `~/.local/share/nvim/site/pack/…`), **not** lazy.nvim/packer. `lua/plugins/init.lua` holds the
  single `vim.pack.add({…})` list and then `require`s one module per topic from `lua/plugins/`
  (`cmake`, `dap`, `git`, `telescope`, `agents`, …); add a plugin by appending to the list and
  putting its setup in the matching module. Load order there matters in one place: `plugins.cmake`
  must come before `plugins.dap`. `lua/plugins/util.lua` holds the shared `cmd_map`/`fn_map` keymap
  helpers. ESP-IDF helpers (`:IdfActivate`, `:IdfSetPort`) live in `lua/plugins/esp-idf.lua`.
  Leader key is `\`. **Whenever a plugin is added to or removed from `vim.pack.add({…})`, update
  the `## Plugins` section of `nvim/README.md` in the same change**: add/remove its row in the
  matching category table (core, appearance, navigation, editing, C/C++, git), keep the plugin
  count in that section's intro line correct, and note the plugin's leader keymaps or that it has
  no config. Do the same when an existing plugin's keymaps change. **`nvim/docs/plugins.html` is
  the full key reference: whenever any keymap is added, changed or removed, plugin or not, update
  it in the same change** so that every key the config binds is listed there.
  One feature is deliberately **not** a plugin: `lua/agents.lua` runs coding agents (claude,
  opencode, …) as `jobstart(argv, { term = true })` terminals keyed by (agent, git root), so
  several run in parallel in one repo. Its agent table and keymaps live in
  `lua/plugins/agents.lua`, and it is documented under `## Agents` in `nvim/README.md`.
  `lua/agent-saves.lua` sends each save's diff to the claude reviewer session, using hooks
  that report claude's state through `nvim/scripts/agent-state.lua`.
- **`skills/`** — Claude Code skills, one directory per skill, each holding a `SKILL.md` (with
  YAML frontmatter carrying `name` and `description`) plus whatever `scripts/` it needs. A new
  skill needs **no Makefile edit** — the wildcard picks up any new subdirectory. `SKILL.md` is a
  skill's documentation; do not add a separate README. `make test` does not cover this tree.
  Current skills: `speedport` (read-only client for the Telekom Speedport router's web UI plus
  the local WiFi diagnostics that go with it — the script is deliberately read-only, do not add
  settings writes to it).
- **`mutt/`, `msmtp/`** — neomutt + msmtp mail config (build/config flags for neomutt are in the
  README). Note `~/.config/mutt` may point at a sibling `shellbox-work` repo, not this one.

## Notes

- Main remote is `server` (`fserver:projects/shellbox`), which `master` tracks. `github`
  (`git@github.com:briansalehi/shellbox.git`) is only a mirror: push to `server` first, then
  `github`. Default branch is `master`.
- `README.md` holds the Fedora package list and the from-source build flags for neomutt and LLVM.
