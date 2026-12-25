# Changelog

All notable changes to `tawan-unlimited` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [3.3.6-proot] - 2026-12-25

### Added

- **Runtime test suite restored** under `tests/`: launcher smoke (JSONC config validate, backup/create/list/restore/prune, sqlite `db info`/`vacuum`/`prune`), update resolver matrix with stubbed curl, and transactional `update` apply (sha256 verification, backup contents, checksum-mismatch abort).
- **CI workflow** `.github/workflows/tests.yml` runs `scripts/preflight.sh` plus the runtime tests on push and pull request.

### Changed

- **OpenCode CLI `1.19.5` → `1.19.6`** (oversized image history replacement, request-too-large compaction/retry fixes).
- **`scripts/preflight.sh`** now verifies `install.sh.sha256` and runs `tests/run.sh` in addition to syntax/JSONC/version checks.

### Fixed

- **GitHub Releases API fallback version format**: the resolver normalized `vX.Y.Z-proot` to `X.Y.Z-proot`, which made `do_update_apply` build a malformed `vX.Y.Z-proot-proot` tag. It now normalizes to `proot-X.Y.Z` like the VERSION mirrors.

## [3.3.5-proot] - 2026-12-22

### Added

- **Installed-file integrity check**: the installer records sha256 of `opencode`, `opencode-proxy` and `openrouter-bridge` in `~/.opencode-proot/manifest.sha256`; `opencode doctor` compares them on every run and reports `OK`, `MODIFIED/MISSING` (critical), or `NO MANIFEST` (warn) for older installs.
- **`opencode update --check`**: print repo, current version, latest version and status without downloading or touching backups.

### Fixed

- **Stale latest-version after a push**: `raw.githubusercontent.com` can serve the previous `main/VERSION` for minutes after a force-push; the resolver now also reads the jsDelivr copy and keeps the higher version, falling back to the Releases API only if both are empty.

## [3.3.4-proot] - 2026-12-22

### Added

- **`opencode db` maintenance**: `db info` shows DB/WAL size, `quick_check`, session/message/part/event counts and the biggest tables; `db vacuum` runs `VACUUM` plus a WAL truncate checkpoint; `db prune [--days N] [--dry-run] [--vacuum]` deletes sessions untouched for N days (default 30) together with their messages, parts, todos and events.
- **`opencode backup list --all`**: the listing now shows a KIND column and includes `preinstall-*` and update snapshots, which can already be restored by name.
- **`opencode-proxy logs -f`**: follow the proxy log live, pass a line count, or `logs watchdog` to read the watchdog log. Same for `openrouter-bridge logs -f`.

### Fixed

- **Watchdog could silently fail to start right after a stop**: the old loop may still hold the `flock` while exiting, so the new loop hit `flock -n` and quit. The loop now waits up to 5s for the lock, and `watchdog-stop` waits for the old PID to exit before returning.

### Changed

- **`opencode doctor --fix` repairs more**: DB `quick_check` result, WAL checkpoint when it exceeds 64MB, stale `proxy.pid`/`watchdog.pid` removal, watchdog restart when missing (unless disabled), and a low-disk warning.

## [3.3.3-proot] - 2026-12-21

### Changed

- **Watchdog is single-instance and remembers a stop**: a `flock` lock prevents duplicate watchdog loops, restarts take a separate lock, and backoff only resets after 3 consecutive healthy checks (not one). `opencode-proxy stop`/`kill` writes `watchdog.disabled` so it cannot resurrect the proxy; `opencode-proxy start` or `watchdog` clears it. `watchdog-status` reports `DISABLED`.
- **Backup prune also trims update backups**: timestamp-only update snapshots are kept to the newest 2 (`OPENCODE_UPDATE_BACKUP_KEEP`) so a 200MB DB copy per update cannot pile up.

### Added

- **`opencode config validate` / `opencode config path`**: validate `opencode.jsonc` (JSONC-aware) without reinstalling, or print its path.

## [3.3.2-proot] - 2026-12-21

### Added

- **`opencode backup prune [N]`**: removes the oldest manual backups and keeps the newest N (`OPENCODE_BACKUP_KEEP`, default 5). New backups prune automatically so the 500MB DB copies cannot pile up unnoticed.
- **Update backup includes the session DB**: `opencode update` snapshots `opencode.db` (sqlite backup API) with the configs, and `opencode update --rollback` restores it.

### Fixed

- **Installer could wipe the launcher mid-update**: CLI extraction unpacked `package/bin/opencode` into `~/.local/bin` and moved it away, so an interrupted CLI re-download left no `opencode` command at all. It now extracts into a private temp dir and never touches the launcher until step 10 rewrites it.
- **`opencode update --rollback` picked the wrong backup**: it sorted names lexicographically, so `preinstall-*` always won over the timestamped update backup. It now selects the newest directory by mtime.

## [3.3.1-proot] - 2026-12-21

### Fixed

- **Log rotation could lose the live log**: `rotate_log` moved the active file with `mv` while the daemon still held its file descriptor, so the visible log stayed empty and writes kept growing the rotated `.1` forever. It now uses copytruncate (`cp` then truncate in place), which works with the daemon's append fd; the old file is kept as `.1` and rotated copies still prune at `LOG_KEEP`.

## [3.3.0-proot] - 2026-12-21

### Added

- **`opencode backup` / `backup list` / `backup restore [latest|name]`**: snapshots `opencode.jsonc`, `tui.json`, `auth.json`, `themes`, proxy config, bridge config, session `storage/`, and the SQLite DB via the sqlite3 backup API (`--no-db` skips the DB; DB is 500MB+). Restores configs, storage, and DB safely even while the DB is live.
- **`opencode doctor --fix`**: auto-repair mode that rewrites broken host/guest DNS, restores an invalid `opencode.jsonc` from the latest valid backup, repairs the `$PREFIX/bin/opencode` symlink and CA bundle link, and starts the proxy if port 8080 is down before re-running the checks.
- **JSONC-aware config merge on install/reinstall**: the installer now deep-merges the default profile into an existing `opencode.jsonc` (user values win, new default models/keys are added, arrays and comments survive until write) instead of skipping the file; invalid JSONC is left untouched.
- **Log rotation + proxy watchdog**: `opencode-proxy` and `openrouter-bridge` rotate logs at 5MB (keep 3, override with `OPENCODE_LOG_MAX_BYTES` / `OPENCODE_LOG_KEEP`); the proxy manager runs a watchdog (`opencode-proxy watchdog|watchdog-stop|watchdog-status`) that probes `/healthz` every 30s and restarts with 5s→300s backoff (`OPENCODE_WATCHDOG=0` disables).

## [3.2.8-proot] - 2026-12-21

### Fixed

- **Doctor DNS false-positive**: the check opened a TCP connection to `1.1.1.1:53`, which many mobile carriers block even when DNS works. It now resolves a real hostname via `socket.getaddrinfo('github.com', 443)`.

## [3.2.7-proot] - 2026-12-21

### Fixed

- **Doctor false-positive JSONC parse failure**: the validator stripped `//` inside URL strings (`https://...`), corrupting the config before parsing. It now strips comments string-aware (and block comments) before the trailing-comma pass.

## [3.2.6-proot] - 2026-12-21

### Fixed

- **Reinstall/update preserves user data**: installer snapshots `opencode.jsonc`, `tui.json`, `auth.json`, `themes`, proxy config and bridge config to `~/.opencode-proot/backups/preinstall-<timestamp>` before any write; bridge config is now deep-merged (existing values win) instead of being regenerated; update rollback restores bridge/tui/auth/themes too.

## [3.2.5-proot] - 2026-12-20

### Changed

- **Launcher keeps cwd-preserving start**: `oc_run` maps the current Termux directory into the guest (`$HOME` -> `/root/...`, other paths bind-mounted) and starts there, so `/sessions` follows the directory you `cd` into instead of always forcing `$HOME`.

## [Unreleased] - 2026-12-19

### Added

- `tests/update-apply-test.sh` — extracts launchers from tags `v3.2.2-proot` and `v3.2.3-proot`, runs `--update` against stubbed main/tag network, asserts resolver -> tag installer + sha256 verification -> installer executed. CI runtime-tests now checks out full history (`fetch-depth: 0`).
- `scripts/release.sh` — one command to bump `VERSION` + `install.sh` + README badge, recompute `install.sh.sha256`, run preflight, commit, tag `v<X.Y.Z>-proot`, push. Keeps `opencode --update` working for every future release.

### Changed

- README Troubleshooting: old `unbound variable` users are told to run `opencode --update` first (works from 3.2.2+ because the argument satisfies `$1`); `device-fixes/unbound-variable.sh` stays as fallback.

## [3.2.4-proot] - 2026-12-19

### Fixed

- **Launcher unbound env vars under `set -u`**: bare `opencode` hit `OPENCODE_MODE: unbound variable`, and Mode 2 hit `OPENROUTER_API_KEY: unbound variable`. Both now use `${VAR:-}` guards. Caught by the new runtime smoke test (not by `bash -n`).
- **README pinned to stale tag** (`v3.2.2-proot`, which had the unbound bug): install one-liner now points to `main`; `scripts/check-versions.sh` asserts the link and badge.

### Added

- `tests/launcher-smoke-test.sh` — renders the generated launcher and executes real dispatch paths (no-arg, `--update`, `kill`, `doctor`) against stubbed `proot-distro`/`curl`.
- `tests/engine-staging-test.sh` — runs the real engine install block twice against stubbed `curl`/`tar` (catches the 3.2.0 self-`mv`).
- `tests/update-resolver-test.sh` — `curl` 403/200 matrix for `resolve_latest_version` (catches the 3.2.1 releases-first bug).
- `scripts/preflight.sh` — single local gate before tag/push; CI `runtime-tests` job runs the same tests, shellcheck is no longer `|| true`.
- `device-fixes/unbound-variable.sh` — shareable one-liner (`curl ... | bash`) that reinstalls latest for users stuck on the 3.2.2/3.2.3 unbound-variable crash; README Troubleshooting entry added.

## [3.2.3-proot] - 2026-12-19

### Fixed

- **Launcher `$1: unbound variable` on no-arg launch**: `set -u` in the launcher made every bare `opencode` invocation abort at the doctor/repair/update dispatch. All positional dispatch now uses `${1:-}` / `${2:-}` guards (launcher + proxy/bridge CLIs), and the installer PREFIX guard is `set -u`-safe.

## [3.2.2-proot] - 2026-12-19

### Fixed

- **Engine install `mv: same file` failure**: 3.2.0 tar-extracted directly to the final engine path, then `mv -f` onto itself, which exits 1 under `set -e` and aborted every reinstall/update at stage=engine. Now extracts, renames to a staging name, then swaps atomically (previous binary kept as `.prev`).

## [3.2.1-proot] - 2026-12-19

### Fixed

- **Updatez resolver VERSION-first**: `resolve_latest_version()` now reads `VERSION` on `main` (no auth, no 403) as the primary channel; the GitHub Releases API is only a fallback. Previously the releases-first order 403'd unauthenticated, there was no Release object per tag, and 3.1.0 launchers stayed silent for 24h behind a poisoned cache — users saw no update prompt at all.

## [3.2.0-proot] - 2026-12-19

### Added

- **Automatic update prompts (Updatez)**: on launch the launcher resolves the newest tagged release (GitHub API, immutable channel — not mutable `main`), compares semver, and prompts `[Y] update / [s] skip this version / [Enter] defer`. Updates download the tagged installer + sha256 sidecar, back up state, install transactionally, and roll back on failure. `opencode update --rollback` restores the last backup. Fetch failures never poison the 24h cache and never block launch. Opt out with `OPENCODE_NO_UPDATE_CHECK=1` or `~/.opencode-proot/no-update-check`. (One-time migration: users on 3.1.0 pull this tag once via the install link; prompts take over after that.)
- **Standalone `diagnose.sh`** (main): read-only bundle that works before the launcher exists; prints a quotable Diag ID. Replaces the former per-device support registry.
- **Failure telemetry**: installer `trap` reports categorized failures (`ENV_*`, `NET_*`, `PROOT_*`, `BIN_*`, `SVC_*`, `CFG_*`, `UPD_*`) with run/install IDs, plus a spool file flushed later. Opt-out is persistent (`~/.opencode-proot/no-telemetry`).
- **`VERSION` single source of truth** + `scripts/check-versions.sh` gate + CI (`.github/workflows/ci.yml`). Version closes `ef1ab87` (PHDR arm64), `5670812` (loader full-scan), `fe94788` (support mode, now removed in favor of diagnose.sh).
- **Muse reasoning effort**: proxy config forces `reasoning.effort=high` (per-model for `muse-ember-1.1-free`) to counter the free-tier default under-reasoning; alias `deepseek-1214` -> `deepseek-v4.1-flash-free`. Note: "redacted thinking" in the UI remains expected — Responses reasoning is hidden by the Chat translation, tokens still run.
- **WARP stack `dual`** instead of forced `ipv6` (IPv4-only carriers; engine enum is ipv4/ipv6/dual — `auto` rejected at load, verified live).

### Changed

- Installer hardening: `set -euo pipefail`, wake-lock, full `LD_*` scrub on every guest login, real DNS resolve preflight, programmatic marker hash (skip apt only when inputs match), atomic binary swaps (never delete the working binary first), bridge config preserves `default_api_key`, stdin-safe self-updates (download file, then `bash file </dev/null`).
- `opencode doctor` is honest: proxy/DNS-guest/disk/ELF-arch/JSONC failures are CRITICAL (exit 2), warnings exit 1 (no more "All operational" while the proxy is down); JSONC validated with comment stripping.
- Removed `opencode support` / `support-fix` registry flow; fixes ship as `device-fixes/<nama>.sh` one-liners after a `diagnose.sh` paste.

## [3.1.0-proot] - 2026-12-19

### Added

- **True 1M-token context for supported free models**: the installer normalizer no longer clamps every free model to `context: 60000` / `output: 8000`. Limits now match the local proxy catalog: `muse-ember-1.1-free`, `hy4-flash-free`, and `nemotron-3.5-super-vl-free` get `context: 1048576`; `subq-savant-1.4-free` gets `4194304`; the rest get their real catalog caps (200k-262k). `opencode.example.jsonc` updated to match.
- **Installer update check**: the launcher checks `main/install.sh` for a newer `INSTALLER_VERSION` at most once per day (cached in `~/.opencode-proot/update-check.json`) and prints `Update available: ... Run 'opencode update' to upgrade.` when one exists. Opt out with `OPENCODE_NO_UPDATE_CHECK=1`.

### Changed

- Telemetry install label bumped to `proot-3.1.0`.

---

## [3.0.0-proot] - 2026-12-18

Based on the earlier `tawan-unlimited` line (v2.0.8).

First release of the proot fork. The glibc-runner compatibility layer is replaced by an Ubuntu 24.04 rootfs managed with `proot-distro`; the proxy stack stays native Termux.

### Added

- **proot-distro Ubuntu 24.04 runtime**: `opencode-bin` v1.19.5 (Bun glibc ELF) now runs inside an Ubuntu 24.04 container on aarch64. Real glibc loader, no shim.
- **Bind-mounted execution**: `proot-distro login ubuntu -b "$HOME/.config/opencode:/root/.config/opencode" -b ... -- ...` maps config, data, and cache into the container. proot-distro default mode also exposes the Termux home at the same path, so `/sdcard` and host files stay reachable without copying. Termux shell rc files are not sourced inside the guest (HOME stays `/root`), avoiding Android `LD_PRELOAD` leakage.
- **`core/provision-ubuntu.sh`**: idempotent `ubuntu:24.04` rootfs bootstrap with a GNU libc loader check and a `~/.opencode-proot/rootfs-version` marker. Flags: `--check` (read-only status) and `--force-reprovision` (re-run guest apt provisioning and rewrite the marker).
- **`tests/test-proot.sh`**: smoke test for `proot-distro` presence, rootfs state, guest GNU libc, host `$HOME` visibility, `opencode-bin --version` inside the container, guest git, and proxy health (`--container NAME`, `--no-proxy`).
- **Preflight and rollback**: binary is exec-checked inside Ubuntu before use; a failed download or failed GLM patch rolls back instead of leaving a broken CLI on `PATH`.
- **GLM 5.3 patch backup/rollback**: the binary is backed up before the 1:1 byte patch and restored if the patch or post-patch check fails.
- **Doctor coverage for proot**: `opencode doctor` now checks `proot-distro`, the Ubuntu rootfs, host `$HOME` visibility, and binary exec inside the container, alongside the existing proxy, DNS, and config checks.
- **Repair path for proot**: `opencode repair` purges the managed binary and reruns the installer/provision pipeline.
- **Rootfs prompt in uninstaller**: uninstall now asks whether to delete the Ubuntu rootfs, in addition to the existing config/session prompt.

### Changed

- **Runtime split**: proxy engine (`opencode2api`, 127.0.0.1:8080), OpenRouter bridge (127.0.0.1:8085), `opencode-proxy`, and `openrouter-bridge` remain native Termux. Only the CLI runs in the container.
- **Install flow**: adds a provisioning step, verifies the CLI tarball against the npm SHA-512, smoke-tests it in Ubuntu, then wires the launcher.
- **Launcher**: starts the proxy, waits on `/healthz`, repairs the session DB, and execs the CLI through `proot-distro` instead of `grun`.
- **Documentation**: README rewritten for the proot architecture, bind-mount behavior, provisioning, and migration.
- **Uninstall flow**: removes the launcher and manager CLIs as before, then offers rootfs cleanup separately from config cleanup.

### Fixed

- **Bionic linker / PHDR crashes**: `Could not find a PHDR: broken executable?` and related `grun`/bionic linker failures are eliminated by running the CLI under a real glibc distro.
- **Plugins disabled in proot**: enabling a local plugin makes opencode run `bun install` inside the guest on first launch, which can spin indefinitely under proot. The installer now removes any `opencode-context-guard` reference/file instead of registering it; the free-model context/output clamps still apply.
- **GLM patch safety**: patching is idempotent and reversible; a failed patch no longer leaves a half-written binary.
- **Broken binary persistence**: preflight re-downloads and re-verifies instead of trusting a truncated or non-executable `opencode-bin`.

### Removed

- **glibc-runner and glibc repo setup**: no `glibc-runner`, `grun`, `glibc-repo`, `ca-certificates-glibc`, `sources.list.d/glibc.list`, or `$PREFIX/glibc` SSL symlinks.
- **Absolute glibc loader invocation**: no more `ld-linux-aarch64.so.1` / `grun` wrapper around the CLI.
- **`termux-chroot` dependency for the proxy**: the proxy engine runs directly under native Termux.
- **glibc compatibility warnings**: the "compatibility bridge, not a native build" caveat no longer applies to the CLI runtime.

---

## Prior history (base project)

The following summarizes earlier `tawan-unlimited` releases up to v2.0.8.

### [2.0.8] - 2026-12-15

- Added `context-guard` plugin (pre-flight trim, output cap, force-compact + auto-resume), absorbed into this line.
- Added compaction config and `context: 60000` / `output: 8000` clamps for free models.
- Updated `opencode2api` to v1.5.2 with SHA-256 verification and free-tier 429 fixes.
- Tuned WARP stack/pool and preserved existing proxy config on reinstall.
- Hardened proxy kill with an anchored binary path match.

### [2.0.7] - 2026-11-09

- Added binary size/exec preflight and runtime auto-recovery for the PHDR failure.
- Guarded `$PREFIX/bin/opencode` against npm/bun ELF overwrites.
- Added `opencode repair` and routed `opencode upgrade` through the installer.
- Disabled autoupdate to avoid pulling unpatched binaries.

### [2.0.6] - 2026-11-06

- Switched WARP egress to `ipv6` to avoid shared IPv4 NAT rate limits.
- Auto-purged sessions stuck on `Free usage limit`.

### [2.0.5] - 2026-11-04

- Added `[trusted=yes]` glibc repo handling and `termux-keyring`.
- Added `ca-certificates-glibc` and propagated `SSL_CERT_FILE` / `SSL_CERT_DIR`.
- Added corrupted SQLite auto-repair and zombie proxy detection.

### [2.0.4] - 2026-11-04

- Added global proxy purge (`opencode-proxy kill`, `opencode kill-proxy`).

### [2.0.3] - 2026-11-04

- Fixed WARP `stack: "dual"` schema, prerequisite detection, and conflicting proxy termination.
- Added real-time diagnostics during proxy startup.

### [2.0.2] - 2026-11-04

- Added `opencode update`.
- Added DNS fallback provisioning and `termux-chroot` daemon binding.

### [2.0.1] - 2026-11-04

- Added self-healing glibc repo provisioning and legacy stub cleanup.
- Updated `opencode doctor` recovery hints.

### [2.0.0] - 2026-11-04

- Added interactive multi-mode launcher (Unlimited Proxy / Dual Gateway).
- Added OpenRouter Autonomous Gateway Bridge (127.0.0.1:8085).
- Added GLM 5.3 reasoning unlock, `opencode doctor`, and config hardening.
- Standardized on OpenCode v1.19.5.

### [1.0.0] - 2026-11-04

- Initial installer for OpenCode on Termux ARM64.
- Integrated `opencode2api` with a Cloudflare WARP pool and `opencode-proxy` manager.
