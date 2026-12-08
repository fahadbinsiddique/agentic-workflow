# Changelog — Agentic Init Framework

All notable changes to the framework are documented here. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow semantic versioning; the CLI version is read from the root `VERSION` file.

Target-project changes belong to that project's `docs/CHANGELOG.md`, not this file.

## [Unreleased]

### Added

- Step 1 npm packaging: `package.json` with `bin.agentic-init`, strict `files` allowlist, and executable `bin/agentic-init` with symlink-safe path resolution.
- Verified local install flow (`npm pack` + isolated temp install) and symlink-on-PATH invocation of `agentic-init`.
- Step 2 skill funnel: `--list-skills`, `--skills ID1,ID2...`, `--activate-skills` (interactive with non-interactive fallback), `lib/skills.sh` registry, manifest `skills` array with `enabled` status, and the advisory `.agentic/SKILLS.md` document. It records installed skill state only; external tools stay behind a separate `--with` declaration.
- Nine skills tracked in manifest: `backend-api`, `code-review`, `database-migration`, `debugging`, `feature-development`, `frontend-development`, `project-audit`, `release-check`, `security-audit`.

### Changed

- P2-02 through P2-08: symlink-parent conflicts are now identical in dry-run and apply; skill IDs are validated against the installed catalog; detection matches content structurally, canonicalizes symlinked roots, uses strongest-rule workspace confidence, and exposes `--detect-depth`; the installed `detect-stack.sh` is a thin `agentic-init --detect` wrapper; hook docs use the resolved Git hook path; profile `adapters` metadata is validated; scripts avoid Bash 4-only constructs and guard empty-array expansion.
- `.agentic/SKILLS.md` records only installed skill state and points external integrations at `--with`/`.agentic/INTEGRATIONS.md`; removal backs it up and removes it.
- Documentation aligned for npm-based local installation and temp-project smoke testing.
- `docs/CLI.md` and `docs/INSTALL.md` updated with skill selection examples.
- Installer and manifest libraries updated for skill-aware install/update/remove.
- Tests: `tests/skills/skills-funnel.sh` (new suite), `tests/run-tests.sh` registered.

## [0.1.0] - 2026-11-26

### Added

- P0 audit and file-to-destination mapping for all 66 bootstrap files (historical records excluded from the public release).
- Source repository skeleton with `framework/`, `adapters/`, `profiles/`, `config/`, `tests/`, and `docs/` separation.
- Parameterized core contract (`{{PROJECT_NAME}}`, `{{PROJECT_STATUS}}`, `{{TECH_STACK}}`, `{{REQUIREMENTS_STATE}}`).
- Agent body / tool-adapter split: universal prompts in `framework/agents/`, OpenCode frontmatter in `adapters/opencode/agents/`.
- Zero-dependency structural check for P1 (`tests/structure/p1-structure.sh`).
- CLI foundation: `bin/agentic-init` with `--help`, `--version`, `--check`, and `--status`.
- Foundation libraries: `lib/common.sh`, `lib/validator.sh`, `lib/backup.sh`, and `lib/installer.sh`.
- `framework/docs/CLI_REFERENCE.md` documenting commands, options, and exit codes.
- Zero-dependency CLI test suites plus `tests/run-tests.sh` (4 suites, 98 assertions).
- P3 manifest-driven installer: `config/manifest.json`, `config/integrations.json`, `lib/manifest.sh`, `lib/render.sh`, `lib/merge.sh`, `lib/hooks.sh`, and `lib/integrations.sh`.
- Managed-block merging that preserves user-owned content outside `<!-- agentic-init:begin/end -->` markers.
- Backup, hash-verified rollback, conflict planning, idempotent re-runs, and explicit removal with preflight.
- Git hook chaining that preserves existing user hooks and restores them on removal.
- Declaration-only external integration seam (`--list-integrations`, `--with`, `--clear-integrations`); no download, execution, or hook/rule override.
- P3 test suites: structure, merge, install, hooks, and rollback (9 suites / 248 assertions at P3).
- P4 read-only detection: `config/detection.json`, `lib/detector.sh`, and `--detect` with weighted evidence, confidence levels, content hints, and workspace/monorepo reporting.
- P4 detector suites: structure and behavior; `tests/run-tests.sh` now runs 11 suites / 318 assertions after review fixes.
- P5 explicit profile manifests for `minimal`, `core`, `full`, and `enterprise`, with schema, metadata, adapters, and file entries.
- `lib/profiles.sh` for registry resolution, profile entry reading, and source-inventory cross-validation.
- P5 suites: profile structure and behavior covering registry mutations, CLI validation exit codes, exact install sets, copied validation, and copied hook chaining; `tests/run-tests.sh` now runs 13 suites / 405 assertions.
- Two portable read-only specialist bodies: `backend-engineer` and `frontend-engineer`.
- Thin generated adapters for all eight roles under OpenCode, Claude Code (`.claude/agents/`), and Kilo Code (`.kilo/agents/`) from documented tool formats.
- Safe install-time include expansion with `--check` validation of safe, existing, non-symlink, non-nested include targets.
- P6 adapter suite covering source ownership, include safety, CLI rejection, full/enterprise generation, copied validation, and core isolation; `tests/run-tests.sh` now runs 14 suites / 446 assertions.
- P7 update/removal hardening: installed-manifest validation before lifecycle actions, a shared dry-run/real removal plan, hard conflicts that `--force` cannot bypass, state-file backups on removal, and profile-change orphan reconciliation.
- P7 suites `tests/updater/p7-update.sh` and `tests/updater/p7-remove.sh`; `tests/run-tests.sh` now runs 16 suites / 545 assertions.
- P8 edge-case suites for hybrid/multi-stack detection, pre-existing hooks/workflows/agent files, invalid target paths, all four profile switches, update/rollback/orphan cases, and declaration-only optional tools; `tests/run-tests.sh` now runs 22 suites / 719 assertions.
- P9 portable test helpers (`t_replace_text`, `t_stat_signature`, `t_hash_file`) in `tests/test-lib.sh`, replacing GNU-only `sed -i`, `stat -c`, and direct `sha256sum` uses in suites.
- MIT `LICENSE` and public release documentation under `docs/`: installation, CLI, profiles, architecture, environment, and release readiness.

### Changed

- `ai_safe_relative` now uses parameter expansion instead of word splitting, so manifest glob characters cannot expand into unrelated paths.
- Independent review fixes: conflicting action flags now exit `2` instead of reporting a misleading success; `--help`/`--version` short-circuit parsing; backup primitives validate containment and symlinks before creating any directory; negative response files are covered by tests.
- P1 gate strengthened earlier in the bootstrap phase to reject bootstrap identifiers across the whole source tree.
- `bin/agentic-init` now performs real install/update/remove/dry-run actions; install modifiers can no longer be combined with inspection actions.
- CLI reference and known-issues register updated for P3 behavior and the declaration-only integration policy.
- CLI reference, README, and known-issues register updated for P4 detection; FKI-003 is resolved and `config/detection.json` is validated by `--check`.
- Profile manifests are now authoritative for install selection; `config/manifest.json` remains the inventory and is cross-validated by `--check`.
- Copied `validate-docs.sh` is manifest-driven and profile-aware, and now validates installed Claude Code/Kilo Code adapters and rejects unresolved include markers; copied `install-hooks.sh` embeds hook bodies and uses the installer's chaining contract.
- `config/manifest.json` and full/enterprise profiles register eight portable bodies and 24 generated adapters; core gains only the two new bodies, keeping its adapter file set unchanged.
- Include validation now rejects symlinked path components, and the copied validator matches only standalone marker lines so documentation prose can describe the marker without false positives.
- `--remove --dry-run` now reports the exact plan a real removal would apply instead of a placeholder message; uninstall backs up its own manifest and integration note.
- `--update` now reconciles files recorded by an earlier, larger profile; modified owned orphans are soft conflicts while managed orphans are stripped without a hash gate. Unsafe paths, symlinked parents/files, and directory records are `CONFLICT_HARD` and abort even with `--force`.
- Test assertions and fixtures are written with GNU/BSD-compatible fallbacks but executed only on Linux here; the full suite was re-run with an empty environment, `/usr/bin:/bin` `PATH`, and `LC_ALL=C`.

### Fixed

- Independent review H-1: staged file selection now advances for `NOOP` entries, so a partial re-run writes each entry's own rendered content.
- Independent review H-2: `update --no-hooks` now carries existing hook records forward, keeping later removal complete.
- Independent review M-1: a failed apply now removes its backup copies and newly created backup directory after restoring files.
- Independent review M-2: hook removal checks for symlinks before restoring a chained user hook, so an external hook target is never replaced.
- Independent review M-3: hook chaining cleans partial user/framework copies and its temporary wrapper on failure.
- P7: hook hash is carried in the removal plan so a matching framework hook is actually deleted; removal state files are restored after a late deletion failure.
- Stale headers in `bin/agentic-init` and `lib/backup.sh` no longer describe P2 deferral.
- P4 independent review M-1: symlinked-file regression now uses a signal-matching filename so the assertion is meaningful.
- P4 independent review M-2: nested workspace child is covered and asserted not to be double-counted.
- P4 independent review M-3: `|`/`,` filename escaping is covered by an odd-filename fixture.
- P4 independent review L-1: `--check` rejects a detection registry with zero rules or zero workspace markers.
- P4 independent review L-2/L-3: zero-dependency runner scope and `--detect` exit-code documentation are current.
- FKI-004: copied validation no longer assumes an adapter-rich bootstrap layout.
- FKI-005: copied hook installation no longer replaces existing hooks.
- P8 independent review: the `--` target case now passes a genuinely dash-prefixed relative path, with a complementary negative assertion; an unused snapshot was removed.

### Notes

- Optional external tools remain manual and advisory; full wiring is deferred until after detection and profile work.
- License is MIT. `v0.1.0` is the initial public release; evidence is Linux-only and does not cover macOS, WSL, Windows, static-analysis tooling, or live adapter enforcement (FKI-013, FKI-008, FKI-010).
