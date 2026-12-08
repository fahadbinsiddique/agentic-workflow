# 2026-12-04 Remediation Log — Phase 2 P2-01 CLI Safety (`AEF-006`, `AEF-007`, `AEF-019`, `AEF-024`)

## Scope and status

- **Batch:** Phase 2 `P2-01` only — harden CLI argument validation, inspection/action separation, `--activate-skills` target preflight, dry-run conflict reporting, and CLI documentation.
- **Findings:** `AEF-006` (Medium), `AEF-007` (Medium), `AEF-019` (Low), `AEF-024` (Low).
- **Completed:** parser and guard changes, `--activate-skills` preflight, hard/soft dry-run wording, documentation updates, the expanded CLI regression suite, and the full verification matrix below.
- **Independent review:** pending. This batch stops after verification; no commit was made and `P2-03` was not started.
- **Production readiness:** `NOT READY`.
- **Repository state:** changes are uncommitted and unstaged.
- **Historical records:** `docs/archive/*`, `docs/reviews/*`, and `docs/remediation/2026-11-27-phase1-remediation.md` were not modified. `docs/remediation/2026-12-04-phase2-p2-02-symlink-planner.md` was not modified.

## Findings and root cause

| Finding | Problem | Root cause |
| --- | --- | --- |
| `AEF-006` | Install modifiers were accepted with inspection actions. `--skills` was missing from the guard entirely; `--list-skills` and `--activate-skills` were also absent from the action list and error text. | The guard tested only `DRY_RUN`, `FORCE`, `HOOKS_ENABLED`, `INTEGRATIONS_CSV`, and `CLEAR_INTEGRATIONS`, and only the original four inspection actions. |
| `AEF-007` | `--activate-skills` dispatched before `ai_validate_target`, so a missing, non-directory, or unwritable target was listed in non-interactive mode instead of failing preflight. | Target validation existed only inside the interactive funnel path. |
| `AEF-019` | `--dry-run --force` reported that conflicts remained and implied `--force` could resolve them, even when the plan contained `CONFLICT_HARD` records that `--force` must never bypass. | The dry-run warning used `ai_count_conflicts`, which combines `CONFLICT` and `CONFLICT_HARD`, and the message did not distinguish them. |
| `AEF-024` | Help claimed `--list-skills` printed activation conditions, `--help`/`--version` short-circuit behavior was undocumented, and a usage test could pass the real repository as a target. | Documentation drifted from behavior; the `p5` usage fixture had already been moved to a temporary target and was verified rather than rewritten in this batch. |

## Implementation

### `bin/agentic-init`

- Added `is_blank`, `require_value`, and `trim_whitespace` helpers.
- `--profile`, `--with`, `--skills`, and the new `--target PATH` now require a non-empty, non-flag-like value. Missing values are usage errors (`2`).
- Added `--target PATH` as an explicit equivalent of the positional `TARGET`. Positional and `--target` forms cannot be combined, and repeated `--target` is rejected. `--target` with a flag-like value is rejected; dash-prefixed target names remain usable after `--`.
- Empty and whitespace-only positional targets are usage errors (`2`). Trailing slashes are normalized; `/` is preserved. Relative paths, spaces, and shell metacharacters remain single arguments.
- `--skills` now parses its CSV with `read -a` instead of unquoted word splitting. This prevents pathname expansion, trims whitespace around IDs, and rejects leading, trailing, doubled, and whitespace-only empty IDs. Duplicate and unknown IDs remain usage errors.
- The inspection guard now covers `--check`, `--status`, `--detect`, `--list-integrations`, `--list-skills`, and `--activate-skills`, and names the offending modifier and action. Profile selectors are treated as install modifiers. `--dry-run`, `--force`, `--with`, `--skills`, `--clear-integrations`, and `--no-hooks` are rejected on every inspection action.
- `--recover` rejects all install modifiers, which it previously parsed and ignored. `--remove --dry-run`, `--remove --force`, and `--remove --no-hooks` remain accepted.
- `--activate-skills` now runs `ai_validate_target` before both the interactive and non-interactive paths. Invalid targets exit `4` without creating `.agentic`; the non-interactive fallback still only lists skills and writes nothing for a valid target.
- Added `warn_dry_run_conflicts`, which distinguishes `CONFLICT_HARD` from `CONFLICT` for install/update and remove dry-runs, and names the active action (`install`, `update`, or `remove`). Hard conflicts say `--force cannot bypass them`; unresolved soft conflicts say `--force cannot resolve` when `--force` is already present, and `without --force` otherwise.
- Help now describes `--target`, accurate `--list-skills` output, and `--help`/`--version` short-circuit order.

### `tests/installer/p2-cli.sh`

The existing suite was extended; no new suite was added, so discovery remains at 28 suites. Coverage now includes:

- Missing, empty, whitespace-only, and flag-like values for `--profile`, `--with`, `--skills`, and `--target`.
- Empty and whitespace-only positional targets, duplicate targets (positional/`--target` and repeated `--target`), flag-like positional targets, and dash-prefixed targets after `--`.
- `--target` equivalence, trailing-slash normalization, relative targets, spaces, and shell metacharacters.
- Strict `--skills` CSV parsing, including empty fields, whitespace trimming, and a literal glob token that must not pathname-expand.
- Inspection-modifier rejection for every inspection action, including profile selectors and `--skills`/`--force` on `--list-skills`.
- `--recover` rejection of every install modifier.
- Read-only and dry-run snapshots proving no `.agentic`, journal, lock, or backup artifacts are created.
- Hard/soft dry-run wording for install/update and remove, including the unresolvable final-file symlink case.
- `--activate-skills` missing, non-directory, unwritable, and valid-target behavior with stdin closed; no hang and no writes on failure.
- `--help`/`--version` short-circuit order and accurate `--list-skills` output.

The suite reports **192 passed, 0 failed**.

### Documentation

- `docs/CLI.md`: documents `--target`, strict value/target validation, inspection and recover modifier rules, accurate `--list-skills`/`--activate-skills` behavior, short-circuit order, and expanded exit-code wording.
- `docs/INSTALL.md`: documents `--target`, accurate `--list-skills` wording, and `--activate-skills` target preflight/read-only fallback.
- `framework/docs/CLI_REFERENCE.md`: documents `--target`, strict validation, inspection/recover modifier rules, accurate skill commands, and short-circuit order.

## Behavior decisions and compatibility

- `--target PATH` is additive. Existing positional targets continue to work.
- Strict option values are a deliberate tightening: a flag-like token after `--profile`, `--with`, `--skills`, or `--target` is now a usage error instead of being consumed as a value.
- Inspection actions now reject profile selectors and skill/install modifiers. This closes the `AEF-006` gap and prevents a read-only action from silently accepting an install-only option.
- `--activate-skills` now requires a valid target even in non-interactive mode. The documented non-interactive listing still works for the default `.` or any valid target; an invalid target exits `4` instead of listing skills. This is the `AEF-007` fix and is documented in both CLI references and `docs/INSTALL.md`.
- `--recover` now rejects modifiers it previously ignored. Recovery behavior itself is unchanged.
- Targets must still already exist. Missing targets and missing parents exit `4` without creation.
- No Phase 1 journal, backup-containment, symlink, or manifest behavior was changed.

## Pre-fix regression evidence

An isolated copy of `HEAD` was created with `git archive HEAD`, the expanded `tests/installer/p2-cli.sh` was copied in, and the suite was run against the pre-fix CLI. Result: **141 passed, 51 failed**, exit `1`. Representative failures include:

- `--check --skills`, `--status --skills`, and `--list-skills --skills` exiting `0` instead of `2`.
- `--activate-skills` listing skills for a missing target instead of exiting `4`.
- `--skills ""` and `--skills "backend-api,"` installing instead of exiting `2`.
- `--target` treated as an unknown option.
- Empty/whitespace targets exiting `4` instead of `2`.
- `--recover --dry-run` and other recover modifiers being ignored.
- Hard-conflict dry-runs omitting the hard-conflict wording, and update dry-runs naming `install` as the failing action.
- Help claiming activation conditions and omitting `--target`/short-circuit documentation.
- The final snapshot failing because a malformed `--skills` invocation mutated the target.

The same suite against the fixed tree reports **192 passed, 0 failed**.

## Verification matrix

All commands were run from the repository root on 2026-12-04. Logs are under `/tmp/opencode/`.

| # | Command | Exit | Exact result |
| --- | --- | --- | --- |
| 1 | `bash tests/run-tests.sh` | `0` | **28 suites discovered, 0 failed, 1,650 assertions** (1,593 suite `Passed:` total + 57 skills), 0 `[FAIL]`, 0 `SKIP`. Log: `p201-final-normal.log`. |
| 2 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **28 suites, 0 failed, 1,650 assertions** (1,593 + 57), 0 `[FAIL]`, 0 `SKIP`. Log: `p201-final-minimal.log`. |
| 3 | `bash tests/installer/p2-cli.sh` | `0` | **192 passed, 0 failed**. Log: `p201-p2cli.log`. |
| 4 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed**. Log: `p201-journal.log`. |
| 5 | `bash tests/installer/p3-interrupted-install.sh` | `0` | **218 passed, 0 failed**. Log: `p201-interrupted.log`. |
| 6 | `bash tests/installer/p3-rollback.sh` | `0` | **34 passed, 0 failed**. Log: `p201-rollback.log`. |
| 7 | `bash tests/installer/p8-symlink-parent.sh` | `0` | **102 passed, 0 failed**. Log: `p201-symlink.log`. |
| 8 | `bash tests/skills/skills-funnel.sh` | `0` | **57 passed, 0 failed**. Log: `p201-skills.log`. |
| 9 | `bash tests/profiles/p5-profiles.sh` | `0` | **69 passed, 0 failed**. Log: `p201-p5.log`. |
| 10 | `bash tests/detector/p4-detect.sh` | `0` | **62 passed, 0 failed**. Log: `p201-detect.log`. |
| 11 | `bash tests/integrations/p8-optional-tools.sh` | `0` | **37 passed, 0 failed**. Log: `p201-integrations.log`. |
| 12 | `bash tests/installer/p8-targets.sh` | `0` | **29 passed, 0 failed**. Log: `p201-targets.log`. |
| 13 | `bash tests/installer/p8-existing-files.sh` | `0` | **31 passed, 0 failed**. Log: `p201-existing.log`. |
| 14 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | Empty log; no syntax errors. |
| 15 | `bash bin/agentic-init --check` | `0` | `framework integrity PASS (agentic-init 0.1.0)`; all registries and profiles `PASS`. |
| 16 | Isolated full install, then installed `validate-docs.sh` | `0` / `0` | Install created 80 files, replaced 0, unchanged 0; validator **10 passed, 0 warnings, 0 failures**. Logs: `p201-install.log`, `p201-validator.log`. |
| 17 | `git diff --check` | `0` | Empty log; no whitespace errors. |
| 18 | Pre-fix isolated suite (`HEAD` + expanded test) | `1` | **141 passed, 51 failed**. Log: `p201-prefix.log`. |

### Exact commands

```bash
# 1. Full suite
bash tests/run-tests.sh

# 2. Minimal environment
env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh

# 3. P2-01 regression suite
bash tests/installer/p2-cli.sh

# 4-6. Phase 1 retained regressions
bash tests/installer/p3-journal-failclosed.sh
bash tests/installer/p3-interrupted-install.sh
bash tests/installer/p3-rollback.sh

# 7. P2-02 regression suite
bash tests/installer/p8-symlink-parent.sh

# 8-13. Focused behavior-preservation suites
bash tests/skills/skills-funnel.sh
bash tests/profiles/p5-profiles.sh
bash tests/detector/p4-detect.sh
bash tests/integrations/p8-optional-tools.sh
bash tests/installer/p8-targets.sh
bash tests/installer/p8-existing-files.sh

# 14. Syntax
bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh

# 15. Framework integrity
bash bin/agentic-init --check

# 16. Installed validator in an isolated full install
T="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-validator.XXXXXX")"
bash bin/agentic-init "$T" --full --no-hooks
bash "$T/scripts/validate-docs.sh"
rm -rf "$T"

# 17. Whitespace
git diff --check

# 18. Pre-fix regression evidence (isolated copy; the working tree is not modified)
MUT="$(mktemp -d /tmp/opencode/p201-prefix.XXXXXX)"
git archive HEAD | tar -x -C "$MUT"
cp tests/installer/p2-cli.sh "$MUT/tests/installer/p2-cli.sh"
(cd "$MUT" && bash tests/installer/p2-cli.sh)  # expect 141 passed, 51 failed
rm -rf "$MUT"
```

## Behavior preserved

- Full suite: **28 suites, 0 failed, 1,650 assertions** in both the normal and minimal environments.
- Phase 1 journal fail-closed: `p3-journal-failclosed.sh` **316 passed, 0 failed**; interrupted-install recovery: **218 passed, 0 failed**; rollback: **34 passed, 0 failed**.
- P2-02 symlink-parent planner: `p8-symlink-parent.sh` **102 passed, 0 failed**.
- Skills funnel: **57 passed, 0 failed**; profile resolution: **69 passed, 0 failed**; detection: **62 passed, 0 failed**; optional integrations: **37 passed, 0 failed**; target handling: **29 passed, 0 failed**; existing-file handling: **31 passed, 0 failed**.
- `--remove --dry-run`, `--remove --force`, and `--remove --no-hooks` remain accepted.
- No test was deleted, skipped, or weakened. The suite count remains 28.

## Notes

- The `p5-profiles.sh` usage fixture already used a temporary target before this batch; it was verified and not rewritten.
- No historical audit, review, or remediation record was modified.
- No commit was made, nothing was staged, and `P2-03` was not started. Independent review is required before committing or proceeding.
