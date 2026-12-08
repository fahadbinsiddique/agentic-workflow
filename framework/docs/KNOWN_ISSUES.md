# Known Issues — Agentic Init Framework

> **Owner:** Maintainer (TBD) · **Last updated:** {{INSTALL_DATE}}
> Framework issues only. Target-project issues belong to the target's own register.

| ID | Severity | Status | Issue | Impact | Next action |
| --- | --- | --- | --- | --- | --- |
| FKI-001 | Blocker | Resolved | CLI foundation previously deferred install/update/remove. | P3 implements the full action set with plans, backups, and exit codes. | None; keep regression tests. |
| FKI-002 | Blocker | Resolved | Manifest-driven install, idempotency, update, and removal were missing. | P3 adds `.agentic/manifest.json`, hash checks, no-op re-runs, and removal preflight. | None; keep regression tests. |
| FKI-003 | High | Resolved | Detector only checked top-level filenames. | P4 adds weighted evidence, confidence levels, structural content hints, workspace/monorepo detection, symlink-safe target canonicalization, and `--detect-depth`; generated directories are pruned. | None; keep regression tests. |
| FKI-004 | High | Resolved | Copied `validate-docs.sh` assumed the bootstrap layout. | P5 derives required files from `.agentic/manifest.json`, reports the installed profile, and skips checks for components that are not installed. | None; keep P5 regression tests. |
| FKI-005 | High | Resolved | Copied `install-hooks.sh` previously replaced existing hooks. | P5 aligns the copied script with P3 chaining: existing hooks are preserved, wrappers use the managed marker, and symlinks are skipped. | None; keep P5 regression tests. |
| FKI-011 | Medium | Deferred | External skills/tools are declaration-only; no upstream install or adapter wiring is automated. | Users must install optional tools manually after review; no context/runtime is imposed by default. | P8 verifies all four IDs with PATH shims that record execution; any future wiring requires explicit approval. |
| FKI-006 | Medium | Resolved | Only 6 agent bodies existed; `backend-engineer` and `frontend-engineer` were missing. | Full/Enterprise profiles were incomplete. | None; both portable bodies are installed and covered by P6 tests. |
| FKI-007 | Medium | Resolved | Claude Code and Kilo Code had only bootstrap wiring. | Adapter validity was unverified. | None; eight generated adapters per tool are checked by the copied validator. |
| FKI-008 | Medium | Deferred | `shellcheck` and `bats` are unavailable; the zero-dependency runner covers P1–P9 (29 suites / 1,683 assertions). | Static analysis and Bats-style assertions remain unavailable; no claim of lint-tool coverage is made. | Add optional tooling only with owner approval; keep the zero-dependency gate authoritative until then. |
| FKI-009 | Low | Resolved | License was not chosen. | None; MIT `LICENSE` is present and the README links to it. | None; publication approval and version decision remain separate owner actions. |
| FKI-010 | Low | Resolved | Kilo Code compatibility was asserted, not tested. | Adapter format could have been guessed. | None for generation: `.kilo/agents/*.md` frontmatter and permissions follow official docs. Live runtime enforcement in a Kilo session remains a manual target-environment check. |
| FKI-012 | High | Resolved | Update/removal plans were partial: remove dry-run did not validate, `--force` could hide unsafe records, removal state was not backed up, and profile downgrades left orphaned files. | P7 shares one validated plan between dry-run and real removal, treats unsafe/symlinked records as hard conflicts, backs up state files, and reconciles orphans on profile change. | None; keep `tests/updater/p7-update.sh` and `tests/updater/p7-remove.sh`. |
| FKI-013 | Medium | Open | Cross-platform execution evidence is limited to one Linux host; macOS, WSL, Windows, Bash 3.2, and other shells were not run. | Production scripts avoid Bash 4-only constructs and guard empty-array expansion, and the structural gate rejects unguarded GNU-only flags, but those are static safeguards, not platform execution. | Run the full suite on each additional target platform when a runner is available; record the exact environment and result before claiming support. |

## Review-fix record

The structural-restructure review findings and their dispositions are preserved in the framework source archive. They are history, not installation assets, and no bootstrap identifier is copied into a target project.
