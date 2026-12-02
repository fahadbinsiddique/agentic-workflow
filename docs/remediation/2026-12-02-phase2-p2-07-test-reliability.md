# 2026-12-02 Remediation Log — Phase 2 P2-07 Test Reliability

## Scope and status

- **Approved work:** Phase 2 batch `P2-07` only: `AEF-016`, the test portions of `AEF-017`, and the test-fixture portion of `AEF-024`.
- **Completed:** deterministic suite auto-discovery, fail-closed negative assertions, content/symlink-aware no-write snapshots, temp-fixture isolation, bounded PTY coverage for `--activate-skills`, non-hanging `< /dev/null` coverage, and explicit failure paths for unwritable targets, modified hooks, hard conflicts, and invalid installed manifests.
- **Not started:** `P2-01`–`P2-06`, `P2-08`, `P2-09`. This batch changes tests only; it does not change installer behavior, production code, schema, APIs, or release status.
- **Independent review:** pending. This log is implementation evidence, not an approval.
- **Production readiness:** `NOT READY`.
- **Historical records:** `docs/archive/*`, `docs/reviews/*`, and `docs/remediation/2026-11-27-phase1-remediation.md` were not modified.

## Findings addressed

### AEF-016 — hardcoded registration and false-positive test patterns

- `tests/run-tests.sh` no longer contains a manual suite list. It discovers exactly one directory level below `tests/` (`tests/*/*.sh`), excludes `tests/test-lib.sh` and `tests/run-tests.sh`, sorts with `LC_ALL=C`, rejects a missing `tests/` directory, rejects an empty discovery set, and rejects zero-byte suites. `--list` exposes the deterministic order for inspection and self-tests.
- `tests/test-lib.sh` now provides `t_file_has` and `t_file_lacks`. Both fail when the inspected file is missing; a negative check can no longer pass merely because the file it was supposed to inspect is absent. The local file-assertion wrappers in `p3-install`, `p8-existing-files`, `p7-update`, `p7-remove`, and `p8-lifecycle` delegate to these helpers.
- Path-only snapshots were replaced with `t_snapshot_tree`, which records path type, symlink target, and a SHA-256 digest for regular files. An in-place content rewrite or a retargeted symlink now changes the snapshot. The helper is used by `p2-cli`, `p4-detect`, `p8-edge`, `p8-lifecycle`, `p8-switches`, `p8-optional-tools`, and the skills suite.
- The skills suite now asserts all nine registered skill IDs, not six. It also covers the interactive `[Q]uit` path, the non-interactive `< /dev/null` path, disable persistence, and a bounded PTY run.
- New `tests/runner/p9-runner.sh` self-tests prove the helpers fail closed: missing file for a positive check, missing file for a negative check, missing needle, present needle for a negative check, content rewrite, symlink retarget, missing snapshot root, deterministic discovery, automatic pickup of a newly added temp suite, rejection of an empty suite, and runner option errors.
- New `tests/installer/p9-failure-paths.sh` covers the previously missing failure paths: an unwritable target (preflight exit `4`, zero mutation, no `.agentic` directory), a modified framework hook removed without `--force` (conflict exit `5`, zero mutation, hook preserved), the same hook with `--force` (modified hook preserved, manifest removed), a symlink destination hard conflict with and without `--force` (exit `5`, zero mutation, symlink and outside target intact), invalid installed-manifest schema during install/update/remove and their dry-runs (exit `6`, zero mutation, manifest preserved), and a malformed manifest record (exit `6`, no rewrite).

### AEF-017 — test portions

- Removed the `eval`-built command in `tests/skills/skills-funnel.sh`; assertions now pass argument arrays.
- Removed the `eval` mutator in `tests/installer/p3-journal-failclosed.sh`; the five invalid-journal fixtures are selected by a `case` block and retain the same five operations and 316 assertions.
- Replaced the hardcoded `/bin/cp` shim in `tests/updater/p8-lifecycle.sh` with the resolved `command -v cp` path.
- PTY coverage uses `script(1)` only after verifying `script -qec` works. If the flag combination is unavailable, the suite prints an explicit `SKIP` notice instead of failing or silently passing. Every external CLI call is bounded by `timeout 60` when `timeout(1)` is available, and the non-interactive funnel path is exercised with `< /dev/null`.
- The suite remains green in the minimal environment (`PATH=/usr/bin:/bin`, `LC_ALL=C`, `LANG=C`).

### AEF-024 — test fixture isolation

- `tests/profiles/p5-profiles.sh` no longer passes the real repository (`.`) to a `--dry-run` invocation that expects a usage error. It uses a temporary directory under its existing `mktemp -d` fixture.
- `tests/skills/skills-funnel.sh` keeps every target and PTY input/transcript in temporary directories and removes them through an `EXIT` trap; per-case `rm -rf` calls are gone.
- All mutating suites use `mktemp -d` with an `EXIT` trap. The four structure suites (`p1-structure`, `p2-structure`, `p3-structure`, `p5-structure`) are read-only static checks and intentionally create no fixture.

## Changes by file

| File | Change |
| --- | --- |
| `tests/run-tests.sh` | Deterministic `tests/*/*.sh` discovery, `--list`, test-only `--root`, empty-suite rejection, explicit summary. |
| `tests/test-lib.sh` | Fail-closed `t_file_has`/`t_file_lacks`; content- and symlink-aware `t_snapshot_tree`. |
| `tests/runner/p9-runner.sh` | New runner/assertion self-test suite (25 assertions). |
| `tests/installer/p9-failure-paths.sh` | New failure-path suite (28 assertions). |
| `tests/skills/skills-funnel.sh` | Array-based assertions, temp trap, bounded calls, all nine skill IDs, non-interactive and PTY coverage, quit path. |
| `tests/installer/p3-journal-failclosed.sh` | `eval` mutators replaced with `case` fixtures; same five invalid journals × five operations (316 assertions). |
| `tests/installer/p2-cli.sh` | Content-aware before/after snapshot of two targets. |
| `tests/installer/p3-install.sh` | Local `file_has`/`file_lacks` delegate to fail-closed helpers. |
| `tests/installer/p8-existing-files.sh` | Local helpers delegate to fail-closed helpers. |
| `tests/updater/p7-update.sh` | Local helpers delegate to fail-closed helpers. |
| `tests/updater/p7-remove.sh` | Local `file_has` delegates to the fail-closed helper. |
| `tests/updater/p8-lifecycle.sh` | Content-aware snapshot; resolved `cp` path; fail-closed helper. |
| `tests/detector/p4-detect.sh` | Content-aware snapshot. |
| `tests/detector/p8-edge.sh` | Content-aware snapshot. |
| `tests/profiles/p8-switches.sh` | Content-aware snapshot. |
| `tests/profiles/p5-profiles.sh` | Real-repository target replaced with a temp fixture. |
| `tests/profiles/p5-structure.sh` | Asserts the runner has no hardcoded registration and discovers both P5 suites. |
| `tests/integrations/p8-optional-tools.sh` | Content-aware no-write snapshot. |

## Behavior preserved

- Every Phase 1 protection remains covered: `AEF-001`–`AEF-005`, `AEF-P1-R4`–`R7`, `REV-JOURNAL-FAILCLOSED`, and `REV-SYMLINKED-MANIFEST-RECOVERY`.
- `tests/installer/p3-journal-failclosed.sh` still exercises the same five invalid committed-journal shapes against `install`, `update`, `remove`, `recover`, and `status`, with the same zero-mutation, journal-preservation, manifest-preservation, backup-preservation, and user-file-preservation assertions (316 passed).
- `tests/installer/p3-interrupted-install.sh` (218 passed) and `tests/installer/p3-rollback.sh` (34 passed) pass unchanged in behavior.
- No test was deleted, skipped, or weakened to obtain a green run. Assertions were added or made stricter.

## Verification evidence

All commands were run from the repository root on 2026-12-02. Exit codes are the actual shell statuses.

| # | Command | Result |
| --- | --- | --- |
| 1 | `bash tests/run-tests.sh` | exit `0`; **27 suites discovered, 0 failed, 1377 assertions** (1320 suite `Passed:` total + 57 skills). Log: `/tmp/opencode/aef-p2-07-normal-final.log`. |
| 2 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | exit `0`; **27 suites, 0 failed, 1377 assertions**. Log: `/tmp/opencode/aef-p2-07-minimal-final.log`. |
| 3 | `bash tests/installer/p3-journal-failclosed.sh` | exit `0`; **316 passed, 0 failed**. Log: `/tmp/opencode/p3-journal-final2.log`. |
| 4 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | exit `0`; no syntax errors. |
| 5 | `bash bin/agentic-init --check` | exit `0`; `framework integrity PASS`; all config/profile manifests `PASS`. |
| 6 | Installed `validate-docs.sh` in a temp full install | exit `0`; **10 passed, 0 warnings, 0 failures**. Log: `/tmp/opencode/validator-final.log`. |
| 7 | `git diff --check` | exit `0`; no whitespace errors. |

### Exact commands

```bash
# 1. Full suite
bash tests/run-tests.sh

# 2. Minimal environment
env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh

# 3. Phase 1 journal fail-closed regression
bash tests/installer/p3-journal-failclosed.sh

# 4. Syntax
bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh

# 5. Framework integrity
bash bin/agentic-init --check

# 6. Installed validator in an isolated full install
T="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-validator.XXXXXX")"
bash bin/agentic-init "$T" --full --no-hooks
bash "$T/scripts/validate-docs.sh"
rm -rf "$T"

# 7. Whitespace
git diff --check
```

### Before/after assertion counts

| State | Suites | Assertions | Failed |
| --- | --- | --- | --- |
| Baseline before `P2-07` | 25 | 1313 (1266 suite total + 47 skills) | 0 |
| After `P2-07` | 27 | 1377 (1320 suite total + 57 skills) | 0 |

The increase is 2 suites and 64 assertions: `p9-runner` (25), `p9-failure-paths` (28), `skills-funnel` (+10), and `p5-structure` (+1). The baseline log is `/tmp/opencode/aef-baseline.log`.

### Additional retained evidence

| Suite | Result |
| --- | --- |
| `tests/installer/p3-interrupted-install.sh` | 218 passed, 0 failed |
| `tests/installer/p3-rollback.sh` | 34 passed, 0 failed |
| `tests/updater/p7-remove.sh` | 52 passed, 0 failed |
| `tests/installer/p8-existing-files.sh` | 31 passed, 0 failed |
| `tests/runner/p9-runner.sh` | 25 passed, 0 failed |
| `tests/installer/p9-failure-paths.sh` | 28 passed, 0 failed |
| `tests/skills/skills-funnel.sh` | 57 passed, 0 failed |

## Repository state

- `git status --short` shows only test files plus this log as `P2-07` changes. The pre-existing `package.json` modification was preserved and not touched. The untracked `docs/planning/` and `project-structure.md` files from earlier work were preserved.
- No production library, CLI, installer, manifest, profile, or framework document was changed by this batch.
- Rollback is a revert of the test-only diff; there is no schema, migration, or installed-state rollback.

## Residual limitations

- PTY tests skip with an explicit notice on systems where `script -qec` is unavailable. In this environment `/usr/bin/script` (util-linux) supports the flag combination, so the interactive tests ran.
- The unwritable-target test skips when the suite runs as `root`; this environment runs as uid `1000`, so it ran.
- Only Linux/Bash 5 was exercised. No macOS, BSD, WSL, Windows, or Bash 3.2 claim is made; that remains `P2-08`.
- Public documentation suite/assertion counts are not regenerated here; that remains `P2-06` (`AEF-013`/`AEF-023` scope).
- The structural registry checks in `p3-structure` and `p4-structure` still use `grep -c` as registry smoke counts. `P2-07` did not turn those into behavioral assertions; exact profile counts, `agentic-init --check`, and the installed validator remain the structural gate.
