# 2026-12-07 Remediation Log — Phase 2 P2-03 to P2-08

## Scope and status

- **Batch:** Phase 2 `P2-03` through `P2-08` — skill install/remove integrity, detection correctness, installed adapter/hook/advisory truth, documentation and profile metadata truth, and cross-platform/toolchain hardening.
- **Findings closed or materially advanced:** `AEF-009`, `AEF-010`, `AEF-011`, `AEF-012`, `AEF-013`, `AEF-014`, `AEF-015`, `AEF-017`, `AEF-018`, `AEF-020`, `AEF-021`, `AEF-022`, `AEF-023`, `AEF-024`; `FKI-011` remains declaration-only by design, and `FKI-008`/`FKI-010`/`FKI-013` remain documented limits.
- **Completed:** implementation, focused regressions, documentation reconciliation, and the full verification matrix below.
- **Independent review:** pending. This batch stops after verification and does not run the queued `P2-09` final release-gate audit.
- **Production readiness:** `NOT READY`.
- **Repository state:** changes are uncommitted and unstaged on `feat/skills-funnel` at `HEAD` `651343e`.
- **Historical records:** `docs/archive/*`, `docs/reviews/2026-11-*`, `docs/reviews/2026-12-02*`, `docs/reviews/2026-12-04*`, and `docs/remediation/2026-11-27-phase1-remediation.md` were not modified. Earlier Phase 2 remediation logs were not modified.

## Findings and root cause

| Finding | Severity | Problem | Root cause |
| --- | --- | --- | --- |
| `AEF-009` | Medium | `--remove` left `.agentic/SKILLS.md` behind; `--status` could report a backups-only remnant as `unknown`. | The generated skill advisory was not part of the uninstall backup/remove set, and the state classifier treated any `.agentic` directory without a manifest as unknown. |
| `AEF-010` | Medium | `package.json[workspaces]` and `Cargo.toml[workspace]` matched prose, so a project that merely mentioned the word was reported as a workspace. | Content hints used a literal substring `grep -Fq` instead of parsing the file structure. |
| `AEF-011` | Medium | A symlinked target root produced a false `unknown` layout and link-based evidence paths. | The accepted target path was not canonicalized before detection, and display evidence retained the caller's link path. |
| `AEF-012` | Medium | Installed `framework/scripts/detect-stack.sh` maintained its own hardcoded stack list and could disagree with `agentic-init --detect`. | Two detection implementations existed instead of one detector truth. |
| `AEF-013` | Medium | Public docs carried stale suite/assertion counts, an obsolete core-profile description, missing CLI flags, and stale detection claims. | Docs were maintained by hand and never checked against the runner, profiles, or detector. |
| `AEF-014` | Medium | Adapter and workflow docs pointed at `.agent/hooks` instead of the Git hook path resolved by the installer. | Documentation drifted from the `git rev-parse --git-path hooks` implementation. |
| `AEF-015` | Medium | `--skills` with a profile that installs no skills (for example `minimal`) could record a phantom manifest skill. | Requested IDs were parsed but not validated against the selected profile's final entries, and manifest skills were added from the raw CSV. |
| `AEF-017` | Medium | Cross-platform and Bash 3.2 claims were unverified; the shell code contained Bash 4-only constructs and unguarded empty-array expansions. | Portability was asserted rather than enforced, and the executing host is Linux/Bash 5 only. |
| `AEF-018` | Medium | The generated `SKILLS.md` advertised external integrations without `--with`, contradicting the declaration-only contract. | Skill advisory generation mixed internal skills with external tool suggestions. |
| `AEF-020` | Low | Workspace confidence summed weak collocated evidence and could overstate confidence. | Workspace scoring aggregated every rule instead of taking the strongest rule. |
| `AEF-021` | Low | The scan depth default (`AI_DETECT_MAX_DEPTH=4`) was undocumented, and truncation was invisible. | The detector had no report line and no CLI control for depth. |
| `AEF-022` | Low | The OpenCode adapter README claimed `architect` had no shell, while its frontmatter permits a read-only Git/`rg`/`ls` allowlist. | The summary table understated the generated permissions. |
| `AEF-023` | Low | Profile `adapters` metadata was inert, and agent bodies appeared duplicated between canonical and adapter copies. | Nothing validated the metadata, and the intentional duplication was undocumented. |
| `AEF-024` | Low | Hygiene wording around activation and advisory state drifted from behavior. | Help/docs text was not tied to the implemented funnel and advisory lifecycle. |

## Implementation

### `P2-03` — skill install/remove integrity (`AEF-009`, `AEF-015`)

- `lib/skills.sh` now exposes the canonical catalog to validation, rejects unknown IDs, and provides `ai_installed_skill_ids`, `ai_skill_source_path_is_plain`, `ai_validate_skill_metadata`, `ai_validate_skills`, and `ai_validate_skill_entries`.
- Skill sources must be regular, non-symlinked `framework/skills/<id>/SKILL.md` files inside the canonical catalog with matching `name` metadata. Unknown directories, symlinked directories/files, traversal-like IDs, and mismatched metadata fail validation with exit `6` before any target write.
- `lib/manifest.sh` validates skill source and destination records as part of `ai_validate_source_entries`.
- `lib/installer.sh` validates every requested `--skills` ID against the selected profile's actual `.agents/skills/<id>/SKILL.md` entries. A profile that does not install skills rejects `--skills` instead of recording a phantom entry. Apply also filters manifest skill records to those present in the final plan as defense in depth.
- Installed skill destinations that are symlinks are `CONFLICT_HARD`; `--force` cannot replace them or write through them.
- Profiles without skills remove a stale `.agentic/SKILLS.md` through the normal backup/journal/rollback path.
- Removal backs up and deletes `.agentic/SKILLS.md` alongside the manifest and integration advisory. Rollback restores it.
- `lib/skills.sh` funnel state now requires an installed manifest and valid installed `SKILL.md` files; it no longer invents catalog entries when nothing is installed.
- `lib/validator.sh` reports a target that retains only `.agentic/backups/` after successful removal as `not-installed`.

### `P2-04` — detection correctness (`AEF-010`, `AEF-011`, `AEF-020`, `AEF-021`)

- `lib/detector.sh` matches content hints structurally: JSON keys for `package.json`, TOML tables for `Cargo.toml`, dependency/token parsing for `pyproject.toml` and `requirements.txt`, and service/image or key parsing for Compose files. Prose mentions are no longer evidence.
- The accepted target root is canonicalized (`cd -P`) before scanning, so a symlinked target reports the real path and uses identical evidence paths.
- Workspace confidence is the maximum rule score in each workspace, not a sum, so weak collocated evidence is not overstated.
- The detector always prints `Workspace scan depth: N` and appends a truncation hint when non-ignored directories remain below the limit.
- `bin/agentic-init` adds `--detect-depth N`: positive integer only, `--detect` only, with `AI_DETECT_MAX_DEPTH` retained as the environment default.
- Detection remains read-only and never selects a profile or installs a runtime. The `AEF-004` explicit rule set is unchanged.

### `P2-05` — installed adapter, hook, and advisory truth (`AEF-012`, `AEF-014`, `AEF-018`)

- `framework/scripts/detect-stack.sh` is now a thin wrapper around `agentic-init --detect "$ROOT"`. It contains no stack rules, reports identical output to the CLI for the same target, and exits `127` with an explicit fallback hint when the CLI is absent.
- Hook documentation in `adapters/claude-code/CLAUDE.md`, `framework/docs/AGENT_WORKFLOW.md`, and `framework/templates/agent-runtime-README.md` now uses the Git hook directory resolved by `git rev-parse --git-path hooks`. The nonexistent runtime `hooks/` template row was removed.
- `.agentic/SKILLS.md` describes installed framework skills only and points external tools at `--with ID` / `.agentic/INTEGRATIONS.md`. It never suggests, downloads, installs, executes, or wires external tools.
- External integrations remain declaration-only (`FKI-011`); the skill path creates no integration advisory without an explicit `--with`.

### `P2-06` — documentation and profile metadata truth (`AEF-013`, `AEF-014`, `AEF-022`, `AEF-023`, `AEF-024`)

- `lib/profiles.sh` treats each profile's `adapters` array as validated metadata: it must name exactly the `adapters/<tool>/` source trees present in the profile's entries, use known tool names, contain no duplicates, and be empty when the profile installs no adapters.
- `docs/RELEASE_READINESS.md`, `docs/ARCHITECTURE.md`, `docs/ENVIRONMENT.md`, and `framework/docs/KNOWN_ISSUES.md` carry the current suite evidence; release readiness remains `NOT READY` until the queued final gate.
- `docs/PROFILES.md` now states that `core` installs all eight canonical specialist bodies, documents validated adapter metadata, and explains intentional canonical/adapter body duplication.
- `docs/ARCHITECTURE.md` documents the canonical body plus checked include-marker adapter model.
- `docs/CLI.md`, `docs/INSTALL.md`, and `framework/docs/CLI_REFERENCE.md` document `--detect-depth`, structural detection, canonicalized roots, strongest-rule workspace confidence, the skill/integration boundary, adapter metadata validation, and `.agentic/SKILLS.md` removal backup.
- `adapters/opencode/README.md` describes the `architect` read-only Git/`rg`/`ls` allowlist accurately.
- `framework/docs/CHANGELOG.md` corrects the earlier external-suggestion claim and records the P2 changes.
- `README.md` no longer claims the installed manifest records adapters; it records file hashes, profile, skills, integrations, hooks, and version.
- New `tests/structure/p2-docs.sh` is a documentation-truth gate over dynamic suite count, profile entry counts, stale hook paths, detection wording, skill/advisory boundary, and architect permissions.

### `P2-08` — cross-platform and toolchain hardening (`AEF-017`)

- `lib/render.sh` no longer uses Bash 4 associative arrays; rendering uses a portable case statement and a guarded key array.
- Unguarded `"${arr[@]}"` expansions in production and test code were converted to `${arr[@]+"${arr[@]}"}` so `set -u` works on Bash 3.2 when arrays are empty.
- `tests/structure/p1-structure.sh` replaces GNU-only `grep -R --exclude-dir` with portable `find` plus `grep`, and adds static gates for Bash 4-only constructs, unguarded GNU-only utility flags, and unguarded empty-array expansion.
- `tests/profiles/p5-structure.sh` uses explicit file paths instead of recursive GNU grep.
- `tests/test-lib.sh` already selects `stat -c` or the BSD `stat -f` fallback; hooks and helpers use portable constructs.
- The suite runs under `env -i`, a minimal `PATH`, and `LC_ALL=C`/`LANG=C`. This is Linux execution plus static portability enforcement, not a claim that Bash 3.2, macOS, BSD, WSL, or Windows were executed.

### Evidence map

| Finding | Primary implementation | Focused regressions |
| --- | --- | --- |
| `AEF-009` | `lib/installer.sh`, `lib/validator.sh` | `tests/updater/p7-remove.sh` backup/removal/rollback; `tests/skills/skills-funnel.sh` empty-funnel state; `tests/updater/p8-lifecycle.sh` |
| `AEF-010` | `lib/detector.sh` structural matching | `tests/detector/p4-detect.sh` prose-negative JSON/TOML/Compose cases |
| `AEF-011` | `lib/detector.sh` canonical root | `tests/detector/p4-detect.sh` symlinked-root canonical evidence |
| `AEF-012` | `framework/scripts/detect-stack.sh` wrapper | `tests/adapters/p6-adapters.sh` identical output, no rules, missing-CLI exit `127` |
| `AEF-013` | docs and `tests/structure/p2-docs.sh` | dynamic suite count, profile counts, detection/skill/hook wording |
| `AEF-014` | adapter/workflow/runtime docs | `tests/adapters/p6-adapters.sh` installed-doc hook paths; `tests/structure/p2-docs.sh` |
| `AEF-015` | `lib/skills.sh`, `lib/manifest.sh`, `lib/installer.sh` | `tests/skills/skills-funnel.sh` minimal/`--skills` rejection and no phantom state; `tests/installer/p2-libraries.sh` catalog validation |
| `AEF-017` | `lib/render.sh`, guarded arrays, structural gate | `tests/structure/p1-structure.sh` static portability checks; full suite in minimal environment |
| `AEF-018` | `lib/skills.sh` advisory generation | `tests/skills/skills-funnel.sh` `--with`/`INTEGRATIONS.md` boundary and no leaked suggestions |
| `AEF-020` | `lib/detector.sh` max workspace score | `tests/detector/p4-detect.sh` weak-collocated-evidence confidence |
| `AEF-021` | `lib/detector.sh`, `bin/agentic-init` | `tests/detector/p4-detect.sh` depth, truncation, and flag validation |
| `AEF-022` | `adapters/opencode/README.md` | `tests/structure/p2-docs.sh` architect allowlist |
| `AEF-023` | `lib/profiles.sh`, `docs/PROFILES.md`, `docs/ARCHITECTURE.md` | `tests/profiles/p5-profiles.sh` stale/unknown/uninstalled adapter metadata; `tests/structure/p2-docs.sh` |
| `AEF-024` | CLI/docs/funnel wording | `tests/skills/skills-funnel.sh`; `tests/installer/p2-cli.sh`; `tests/structure/p2-docs.sh` |

## Behavior decisions and compatibility

- `--skills` is now strict against the selected profile. Requesting a skill the profile does not install is a validation error (`6`), not a silent phantom record. `core`, `full`, and `enterprise` keep all nine skills; `minimal` keeps none.
- Installed skill symlinks, whether a `SKILL.md` file or a skill directory component, are hard conflicts. The installer never follows or replaces them, even with `--force`.
- Profiles without skills remove stale `.agentic/SKILLS.md` through backup, journal, and rollback. Removal of an installation backs up and removes the document.
- Skill activation requires an installed manifest plus regular installed `SKILL.md` files. The advisory document records installed state only; external tools remain under `--with`/`INTEGRATIONS.md`.
- Content hints are structural, not literal. This is intentionally stricter and stops prose false positives without changing the explicit rule IDs or profile-selection behavior.
- Workspace confidence changes from a sum to the strongest rule. This can lower confidence where weak evidence was previously aggregated; it is the documented, correct semantics.
- `--detect-depth` is additive. `AI_DETECT_MAX_DEPTH` remains supported. Detection stays read-only.
- Profile `adapters` metadata remains, but it is now consumed and validated. A profile whose metadata disagrees with its entries fails `--check` with exit `6`.
- Canonical agent bodies and expanded adapter bodies remain intentionally duplicated because adapters add tool frontmatter. Checks keep the include marker and body aligned; adapters are not a second source of truth.
- No Phase 1 journal, backup-containment, symlink, provenance, or fail-closed behavior was weakened.

## Pre-fix regression evidence

An isolated copy of `HEAD` `651343e` was created with `git archive HEAD`. The new or expanded suites were copied in unchanged and run against that pre-fix tree:

| Suite | Pre-fix result | Representative failures |
| --- | --- | --- |
| `tests/structure/p2-docs.sh` | **7 passed, 27 failed** | Stale suite counts, obsolete core profile wording, missing `--detect-depth`, stale `.agent/hooks` docs, understated architect permissions. |
| `tests/detector/p4-detect.sh` | **65 passed, 11 failed** | Prose `workspaces` treated as a marker; commented Cargo table treated as a marker; summed workspace confidence; symlink evidence path retained the link; no depth line or truncation hint. |
| `tests/adapters/p6-adapters.sh` | **45 passed, 10 failed** | Installed `detect-stack.sh` still contained stack rules and diverged from the CLI; missing-CLI path did not exit `127`; `.agent/hooks` references remained. |
| `tests/skills/skills-funnel.sh` | **66 passed, 13 failed** | `SKILLS.md` leaked external suggestions; `minimal --skills` installed and recorded phantom skills; empty funnel hung without installed skills. |
| `tests/installer/p8-symlink-parent.sh` | **110 passed, 1 failed** | The symlinked `SKILL.md` was already rejected as a generic conflict, but the new specific `skill destination is a symlink` reason was absent. |

The first full post-fix suite run then exposed one regression in the new strict skill validation: an implicit profile downgrade carried previously installed skills into `--skills` and failed instead of reconciling them. `p8-switches`, `p7-update`, and `p8-lifecycle` failed for that reason. `bin/agentic-init` now filters carried (non-explicit) skills to the effective profile while keeping explicit `--skills` requests strict; the affected suites and the full suite were rerun.

## Verification matrix

| Suite | Result |
| --- | --- |
| `bash tests/run-tests.sh` | **29 suites / 1,768 assertions / 0 failures** (normal); **29 suites / 1,683 assertions / 0 failures** (minimal) |
| `bash bin/agentic-init --check` | PASS — framework integrity, three registries, all four profiles, include targets, hook sources |
| `bash tests/installer/p2-cli.sh` | **192 passed, 0 failed** |
| `bash tests/installer/p3-journal-failclosed.sh` | **316 passed, 0 failed** |
| `bash tests/installer/p3-interrupted-install.sh` | **218 passed, 0 failed** |
| `bash tests/installer/p3-rollback.sh` | **34 passed, 0 failed** |
| `bash tests/installer/p8-symlink-parent.sh` | **110 passed, 0 failed** |
| `bash tests/skills/skills-funnel.sh` | **85 passed, 0 failed** |
| `bash tests/profiles/p8-switches.sh` | **39 passed, 0 failed** |
| `bash tests/profiles/p5-profiles.sh` | **73 passed, 0 failed** |
| `bash tests/detector/p4-detect.sh` | **76 passed, 0 failed** |
| `bash tests/detector/p4-structure.sh` | **13 passed, 0 failed** |
| `bash tests/adapters/p6-adapters.sh` | **47 passed, 0 failed** |
| `bash tests/updater/p7-update.sh` | **47 passed, 0 failed** |
| `bash tests/updater/p7-remove.sh` | **60 passed, 0 failed** |
| `bash tests/updater/p8-lifecycle.sh` | **18 passed, 0 failed** |
| `bash tests/structure/p1-structure.sh` | **13 passed, 0 failed** |
| `bash tests/structure/p2-docs.sh` | **33 passed, 0 failed** |
| `bash tests/structure/p1-structure.sh` | **Portability static gates** |
| `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | Syntax OK; `git diff --check` clean |
| Minimal environment (`env -i PATH=/usr/bin:/bin LC_ALL=C LANG=C TMPDIR=/tmp`) | **29 suites / 1,683 assertions / 0 failures** |
| Full environment (no env restriction) | **29 suites / 1,768 assertions / 0 failures** |


## Residual limits

- Only Linux x86_64 with GNU Bash 5.3.9 and GNU coreutils was executed. Bash 3.2, macOS, BSD, WSL, and Windows were not available. Portability evidence is static gate coverage plus guarded shell constructs, not platform execution.
- `shellcheck` and `bats` remain unavailable; the zero-dependency runner is authoritative (`FKI-008`).
- Generated adapter permissions remain advisory; live enforcement in Claude Code, OpenCode, and Kilo Code sessions is a manual target-environment check (`FKI-010`).
- No live external Agent Skills runtime was available. Bundled skills pass static and installed-layout validation only.
- External tools remain declaration-only and are never installed or executed (`FKI-011`).
- Production readiness remains `NOT READY` until the queued `P2-09` final release-gate audit is run and passes.
