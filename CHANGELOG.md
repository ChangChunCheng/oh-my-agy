# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.0.0] - 2026-12-21

First stable release of **oh-my-agy**, graduating `1.0.0-rc.0` through `1.0.0-rc.3` into GA.

### Highlights

- **oh-my-status**: themeable statusline with 9 themes and 7 layouts (including `fancy2`), cached git stats with configurable timeout (`GIT_TIMEOUT`) and `.git/HEAD` slow-repo fallback (`GIT_STATUS_MODE`), all-family quota row (`QUOTA_FAMILY=all`), context/mode/cost/tasks extras, and Windows Git Bash path/CRLF support.
- **oh-my-knowledge**: local, git-versioned knowledge base (`kb-setup`, `kb-lookup`, `kb-distill`, `kb-handoff`, `kb-lint`), `SessionStart` / `PreInvocation` / `Stop` hooks, cross-plugin auto-handoff with `oh-my-status`, prerequisite checker (`check-deps.sh`), and macOS Homebrew auto-detection.
- **Installation**: install both plugins from the repository URL or install a single plugin via its GitHub subdirectory URL.

### Fixed

- **oh-my-knowledge**: resolved fallback plugin root via `omk_native_path` in `hooks/session-start.sh` when `PLUGIN_ROOT` is unset, ensuring consistent physical/native script paths across symlinked directories and Windows Git Bash.

## [1.0.0-rc.3] - 2026-12-09

### Added

- **oh-my-status**: added `fancy2` layout with inline primary quota bars, 9-step Nerd Font circle meters for secondary quota families, and a dedicated CLI-colored cycle-mode line.
- **oh-my-status**: added `GIT_STATUS_MODE` (`auto` | `branch` | `off`) and `GIT_TIMEOUT` (default `2` seconds) configuration options, with total-budget timeout enforcement (`timeout` / `gtimeout` / `perl` alarm fallback), zero-fork `.git/HEAD` branch fallback, and a slow-repo cooldown (`gitcache-*.slow`) that tracks live `.git/HEAD` branch switches without re-triggering timeouts.

### Changed

- **Documentation**: added single-plugin install URLs and Windows / shared knowledge base notes in `README.md`, `README.zh-TW.md`, and plugin READMEs.

### Fixed

- **oh-my-status**: prevented `Statusline error (command failed: signal: killed)` on slow filesystems (such as WSL `/mnt/*` 9p/drvfs or large repositories) where `git status` exceeds `agy`'s 5-second timeout and previously blocked cache writes.
- **oh-my-status**: hardened Windows Git Bash path resolution (`configure.sh`), CRLF handling for Windows `jq.exe`, and `fancy2` primary quota family alignment with `model.id`.
- **oh-my-status**: ensured every layout exits 0 when the optional quota row is empty (e.g. startup `{}` or missing `.quota`).

## [1.0.0-rc.2] - 2026-11-26

### Changed

- **oh-my-status**: display all active quota families reported by `agy` (e.g. `gemini` and `3p`) on a single row by default (`QUOTA_FAMILY=all`), while retaining `auto`, `gemini`, and `3p` single-family modes. Updated all 6 layouts, `preview.sh`, tests, and README.

### Fixed

- **oh-my-status**: map `Orchestrator` models to the `gemini` quota family in `QUOTA_FAMILY=auto` mode (when `agy` puts the display name in `.model.id`).

## [1.0.0-rc.1] - 2026-11-26

### Added

- **oh-my-knowledge**: `scripts/check-deps.sh` prerequisite checker (run as step 0 of `kb-setup`) and shared dependency helpers (`omk_install_hint`, `omk_resolve_gawk`, `omk_resolve_gnu_find`, `omk_resolve_jq`) with unit tests (`tests/knowledge/test-deps.sh`).
- **macOS Homebrew auto-detection**: `oh-my-knowledge` scripts and hooks automatically detect `gfind` and Homebrew-installed `gawk`, `findutils`, and `jq` under `/opt/homebrew` and `/usr/local` even when `gnubin` is not prepended to `PATH`.

### Changed

- **Explicit install prompts for missing tools**:
  - `oh-my-knowledge` (`check-deps.sh`, `lint.sh`, `search.sh`, `check-move.sh`, `init.sh`, and `kb-setup` / `kb-lookup` / `kb-lint` skills) now detect missing `gawk`, GNU `find`, `jq`, or `git` and print the exact platform install command (`brew`, `apt`, `dnf`, `pacman`, `zypper`, `apk`, or `winget`).
  - `oh-my-status` (`configure.sh` and `status-setup` skill) now checks for `jq 1.7+` (`--raw-output0`) and prints the exact platform install or upgrade command.
- **Documentation**: expanded platform install instructions in `README.md`, `README.zh-TW.md`, and plugin READMEs.

### Fixed

- **README badges on GitHub web**: replaced dynamic `img.shields.io/github/*` badges (which intermittently returned HTTP 504 via GitHub Camo) with reliable static badges.

## [1.0.0-rc.0] - 2026-11-25

First release candidate: the Antigravity CLI (`agy`) port of the Claude Code plugins in [oh-my-claude](https://github.com/sw-willie-wu/oh-my-claude).

### Added

- **oh-my-status**: a themeable statusline with 9 themes (`catppuccin`, `dracula`, `nord`, `gruvbox`, `tokyonight`, `onedark`, `solarized`, `rosepine`, `mygo`) and 6 layouts (`default`, `minimal`, `powerline`, `pure`, `fancy`, `mygo`).
  - Reads the agy statusLine JSON: model with a `[1M]` tag for large context windows, account (email or plan tier), and a context meter.
  - Quota meters for the `gemini` and `3p` families (5h and weekly buckets), with a reset countdown above 80% used.
  - Optional extras: execution mode, estimated cost, and running background tasks and subagents.
  - Cached git information, invalidated when `.git` refs or the index change.
  - Skills: `status-setup`, `status-theme`, `status-themes`.
  - A `SessionStart` hook that copies the runtime and creates `status.conf` on first run.
- **oh-my-knowledge**: a local, git-versioned knowledge base.
  - Skills: `kb-setup`, `kb-lookup`, `kb-distill`, `kb-handoff`, `kb-lint`.
  - Hooks: `SessionStart` (injects the knowledge-base location and project memory), `PreInvocation` (reminds the agent to run `kb-lookup` on problem-style prompts), and `Stop` (automatic handoff).
  - Project memory kept under `~/.gemini/oh-my-agy/projects/`.
  - Settings in `~/.gemini/oh-my-agy/knowledge.conf`.
- **Cross-plugin auto-handoff**: oh-my-status writes context usage to `~/.gemini/oh-my-agy/state/ctx-<conversation id>`, which the oh-my-knowledge `Stop` hook reads to trigger `kb-handoff`.
- **Installation** in one command from the GitHub URL, which installs both plugins: `agy plugin install https://github.com/ChangChunCheng/oh-my-agy`.
- **Test suite** under `tests/`, run with `bash tests/run.sh`.
- MIT license.

### Known limitations

- No third-party marketplace manifest: agy documents none, so this repository is not published as a marketplace.
- Per-plugin subfolder install URLs are not supported; the repository URL installs both plugins.
- The `/clear` command in the TUI has not been tested live.
