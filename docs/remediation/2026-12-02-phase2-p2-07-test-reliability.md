# 2026-12-02 Remediation Log — Phase 2 P2-07 Test Reliability

## Scope and status

- **Approved work:** Phase 2 batch `P2-07` only: `AEF-016`, the test portions of `AEF-017`, and the test-fixture portion of `AEF-024`.
- **Completed:** deterministic suite auto-discovery, fail-closed negative assertions, content/symlink-aware no-write snapshots, temp-fixture isolation, bounded PTY coverage for `--activate-skills`, non-hanging `< /dev/null` coverage, and explicit failure paths for unwritable targets, modified hooks, hard conflicts, and invalid installed manifests. Review conditions C1–C2 were closed on 2026-12-03; C3 was fully closed on 2026-12-04 after an independent re-review found the first guard too narrow. The closure includes `grep`-status-aware file assertions, fail-closed `--list`, permanent runner fail-closed self-tests, and a fail-closed hardcoded-suite guard with pattern self-tests.
- **Not started:** `P2-01`–`P2-06`, `P2-08`, `P2-09`. This batch changes tests only; it does not change installer behavior, production code, schema, APIs, or release status.
- **Independent review:** completed 2026-12-02 (`docs/reviews/2026-12-02-phase2-p2-07-review.md`). C1–C2 closed 2026-12-03. A 2026-12-03 independent re-review found C3 only partially closed and raised F1–F5; all findings were addressed on 2026-12-04. Final re-review pending. This log is implementation evidence, not an approval.
- **Production readiness:** `NOT READY`.
- **Historical records:** `docs/archive/*`, `docs/reviews/*`, and `docs/remediation/2026-11-27-phase1-remediation.md` were not modified.

## Findings addressed

### AEF-016 — hardcoded registration and false-positive test patterns

- `tests/run-tests.sh` no longer contains a manual suite list. It discovers exactly one directory level below `tests/` (`tests/*/*.sh`), excludes `tests/test-lib.sh` and `tests/run-tests.sh`, sorts with `LC_ALL=C`, rejects a missing `tests/` directory, rejects an empty discovery set in both run and `--list` modes, and rejects zero-byte suites. `--list` exposes the deterministic order for inspection and self-tests but fails closed on an empty discovery set, so it cannot report a vacuous success.
- `tests/test-lib.sh` now provides `t_file_has` and `t_file_lacks`. Both fail when the inspected file is missing or cannot be read. The `grep` status is distinguished explicitly: `0` means a match, `1` means no match, and `>1` means a read or other error. A negative check can no longer pass merely because the file it was supposed to inspect is absent or unreadable. The local file-assertion wrappers in `p3-install`, `p8-existing-files`, `p7-update`, `p7-remove`, and `p8-lifecycle` delegate to these helpers.
- Path-only snapshots were replaced with `t_snapshot_tree`, which records path type, symlink target, and a SHA-256 digest for regular files. An in-place content rewrite or a retargeted symlink now changes the snapshot. The helper is used by `p2-cli`, `p4-detect`, `p8-edge`, `p8-lifecycle`, `p8-switches`, `p8-optional-tools`, and the skills suite.
- The skills suite now asserts all nine registered skill IDs, not six. It also covers the interactive `[Q]uit` path, the non-interactive `< /dev/null` path, disable persistence, and a bounded PTY run.
- New `tests/runner/p9-runner.sh` self-tests prove the helpers fail closed: missing file for a positive check, missing file for a negative check, missing needle, present needle for a negative check, unreadable (`chmod 000`) positive and negative targets, content rewrite, symlink retarget, missing snapshot root, deterministic discovery, automatic pickup of a newly added temp suite, rejection of an empty suite, a missing `tests/` directory in run and `--list` modes with diagnostics, empty discovery in run and `--list` modes, failing-suite propagation, and runner option errors. The suite reports 37 assertions in a non-root run; the unreadable-target checks print a clean `SKIP` and the count is 35 when run as root.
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
- All mutating suites use `mktemp -d` with an `EXIT` trap. The three structure suites (`p1-structure`, `p2-structure`, `p3-structure`) are read-only static checks and intentionally create no fixture. `p5-structure` creates a temporary probe directory for its hardcoded-suite guard self-test and removes it through an `EXIT` trap; it does not mutate the repository.

## Changes by file

| File | Change |
| --- | --- |
| `tests/run-tests.sh` | Deterministic `tests/*/*.sh` discovery; fail-closed run and `--list` modes; test-only `--root`; empty-suite rejection; explicit summary. |
| `tests/test-lib.sh` | Grep-status-aware, fail-closed `t_file_has`/`t_file_lacks`; content- and symlink-aware `t_snapshot_tree`. |
| `tests/runner/p9-runner.sh` | Runner/assertion self-test suite (37 assertions; 35 as root). |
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
| `tests/profiles/p5-structure.sh` | Fail-closed hardcoded-suite guard (catches `+`, `@`, spaces, `.SH`; ignores globs/placeholders), permanent pattern self-tests, and discovery of both P5 suites. |
| `tests/integrations/p8-optional-tools.sh` | Content-aware no-write snapshot. |

## Behavior preserved

- Every Phase 1 protection remains covered: `AEF-001`–`AEF-005`, `AEF-P1-R4`–`R7`, `REV-JOURNAL-FAILCLOSED`, and `REV-SYMLINKED-MANIFEST-RECOVERY`.
- `tests/installer/p3-journal-failclosed.sh` still exercises the same five invalid committed-journal shapes against `install`, `update`, `remove`, `recover`, and `status`, with the same zero-mutation, journal-preservation, manifest-preservation, backup-preservation, and user-file-preservation assertions (316 passed).
- `tests/installer/p3-interrupted-install.sh` (218 passed) and `tests/installer/p3-rollback.sh` (34 passed) pass unchanged in behavior.
- No test was deleted, skipped, or weakened to obtain a green run. Assertions were added or made stricter.

## Verification evidence

All commands were run from the repository root on 2026-12-02. Exit codes are the actual shell statuses. The 2026-12-03 condition-closure rerun is recorded separately below.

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
| After C1–C2 closure (2026-12-03) | 27 | 1387 (1330 suite total + 57 skills) | 0 |
| After F1–F5 follow-up (2026-12-04) | 27 | 1398 (1341 suite total + 57 skills) | 0 |

The P2-07 increase is 2 suites and 64 assertions: `p9-runner` (25), `p9-failure-paths` (28), `skills-funnel` (+10), and `p5-structure` (+1). The 2026-12-03 condition closure added 10 assertions in `p9-runner` (25 → 35). The 2026-12-04 F1–F5 follow-up added 11: `p9-runner` +2 (35 → 37) and `p5-structure` +9 (22 → 31). The baseline log is `/tmp/opencode/aef-baseline.log`.

### Additional retained evidence

| Suite | Result |
| --- | --- |
| `tests/installer/p3-interrupted-install.sh` | 218 passed, 0 failed |
| `tests/installer/p3-rollback.sh` | 34 passed, 0 failed |
| `tests/updater/p7-remove.sh` | 52 passed, 0 failed |
| `tests/installer/p8-existing-files.sh` | 31 passed, 0 failed |
| `tests/runner/p9-runner.sh` | 37 passed, 0 failed (35 assertions as root, plus a clean `SKIP` notice) |
| `tests/profiles/p5-structure.sh` | 31 passed, 0 failed |
| `tests/installer/p9-failure-paths.sh` | 28 passed, 0 failed |
| `tests/skills/skills-funnel.sh` | 57 passed, 0 failed |

## Condition closure — C1–C3 (2026-12-03, completed 2026-12-04)

The independent review at `docs/reviews/2026-12-02-phase2-p2-07-review.md` approved P2-07 with conditions C1 and C2 and recommended C3. C1 and C2 were closed on 2026-12-03. A 2026-12-03 independent re-review found C3 only partially closed: the guard missed `+`, `@`, spaces, and `.SH`, swallowed `grep` errors (F1/F4), and the log overstated closure (F2); two coverage gaps remained (F3/F5). All five findings were addressed on 2026-12-04. The review file and all earlier audit/review records were left untouched.

### C1 — unreadable negative targets fail closed

`tests/test-lib.sh` now captures the `grep -qF` status instead of treating it as a boolean. `t_file_lacks` passes only on exit `1` (readable, no match) and fails on `0` (match) and `>1` (read error). `t_file_has` makes the same distinction, so a read error is reported as "cannot inspect" rather than "missing needle". The wrappers in `p3-install`, `p8-existing-files`, `p7-update`, `p7-remove`, and `p8-lifecycle` call the helpers directly and inherit the behavior.

Direct probe as uid `1000` with a mode-`000` file:

```text
grep: /tmp/opencode/c1-probe.../unreadable: Permission denied
[FAIL] unreadable negative target (cannot inspect .../unreadable: grep exit 2)
TEST_FAIL=1
```

`p9-runner` now asserts the unreadable case for both `t_file_has` and `t_file_lacks` and prints a clean `SKIP` when run as root. Its cleanup restores permissions before removing the fixture. Mutating `t_file_lacks` back to pass-on-error produced 36 passed, 1 failed, exit `1`; mutating `t_file_has`'s error branch to pass produced the same result (F3).

### C2 — `--list` and run mode both fail closed

`tests/run-tests.sh` now checks for an empty discovery set before the `--list` branch. A missing `tests/` directory and an empty discovery set both exit `1` with a clear diagnostic in run and `--list` modes; `--list` can no longer report a vacuous success. `p9-runner` permanently asserts missing `tests/` in both modes including the diagnostic (F5), empty discovery in both modes including the diagnostic, and failing-suite propagation (`exit 1` and `Suites failed: 1`).

Direct probe:

```text
run-tests: no test suites discovered under /tmp/opencode/c2-empty.../tests/*/*.sh
EMPTY_LIST_EXIT=1
EMPTY_RUN_EXIT=1
```

A mutation that exempted `--list` from the empty check produced 35 passed, 2 failed, exit `1`.

### C3 — fail-closed hardcoded-suite guard

`tests/profiles/p5-structure.sh` now uses one guard function for the real check and its self-tests:

```bash
suite_path_re='tests/[^/|*<>]+/[^/|*<>]+\.sh'
suite_path_match() { grep -inE "$suite_path_re" "$1"; }
```

The pattern rejects hardcoded `tests/<dir>/<suite>.sh` paths including `+`, `@`, spaces, and `.SH`, while ignoring the `tests/*/*.sh` glob, the `tests/<dir>/<suite>.sh` placeholder, one-level helper paths, and the `tests/test-lib.sh|tests/run-tests.sh` case statement. The guard fails on `grep` exit `>1` instead of passing vacuously (F4). Fixed positive and negative samples are self-tested permanently, so narrowing the pattern or removing `-i` is caught.

The current runner has no matches. Injecting `tests/alpha/one.sh` into an isolated copy produced `[FAIL] runner hardcodes suite path(s): ...` and exit `1`. The old narrow pattern produced 3 probe failures (`+`, `@`, space), and removing `-i` produced 1 failure (`.SH`). An unreadable runner produced `[FAIL] cannot inspect tests/run-tests.sh for hardcoded suite paths (grep exit 2: ...)` and exit `1`.

### Re-review findings addressed (2026-12-04)

| Finding | Fix | Evidence |
| --- | --- | --- |
| F1 — C3 pattern missed `+`, `@`, spaces, `.SH` | Broadened pattern; permanent positive/negative probes | Old pattern → 3 probe failures; `-i` removed → 1 failure |
| F2 — log overstated C3 closure | Status, counts, and this section corrected | C1–C2 dated 2026-12-03; C3 completion dated 2026-12-04 |
| F3 — no `t_file_has` unreadable test | Both helpers exercised on a mode-`000` target | Mutated `t_file_has` error branch → 36/1, exit `1` |
| F4 — C3 guard swallowed `grep` errors | Guard distinguishes `0`/`1`/`>1`; `>1` fails | Unreadable runner → `cannot inspect ... grep exit 2`, exit `1` |
| F5 — missing-tests `--list` diagnostic unasserted | Added diagnostic assertion | p9-runner now 37 assertions |

### Verification matrix (2026-12-03, historical)

All commands were run from the repository root. Exit codes are the actual shell statuses.

| # | Command | Exit | Result |
| --- | --- | --- | --- |
| 1 | `bash tests/runner/p9-runner.sh` | `0` | **35 passed, 0 failed**; 0 SKIP as uid `1000`. |
| 2 | `bash tests/run-tests.sh` | `0` | **27 suites discovered, 0 failed, 1387 assertions** (1330 suite total + 57 skills); 0 `[FAIL]`, 0 `SKIP`. Log: `/tmp/opencode/close-c1c3-normal.log`. |
| 3 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **27 suites, 0 failed, 1387 assertions**; 0 `[FAIL]`, 0 `SKIP`. Log: `/tmp/opencode/close-c1c3-minimal.log`. |
| 4 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed**. Log: `/tmp/opencode/close-c1c3-journal.log`. |
| 5 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | No syntax errors. |
| 6 | `bash bin/agentic-init --check` | `0` | `framework integrity PASS`; all config/profile manifests `PASS`. Log: `/tmp/opencode/close-c1c3-check.log`. |
| 7 | Full install into a temp target, then installed `validate-docs.sh` | `0` / `0` | Install exit `0`; validator **10 passed, 0 warnings, 0 failures**. Logs: `/tmp/opencode/close-c1c3-install.log`, `/tmp/opencode/close-c1c3-validator.log`. |
| 8 | `git diff --check` | `0` | No whitespace errors. |

### Mutation probes (2026-12-03, historical)

| Probe (isolated copy) | Result |
| --- | --- |
| C1: restore pass-on-grep-error in `t_file_lacks` | 34 passed, 1 failed, exit `1` |
| C2: exempt `--list` from the empty-discovery check | 33 passed, 2 failed, exit `1` |
| C3: inject `tests/alpha/one.sh` into the runner | 21 passed, 1 failed, exit `1` |

The unreadable-target checks ran as uid `1000`. When run as root they print `SKIP: unreadable-target assertion check requires a non-root user`, so the suite remains clean on root CI.

### Verification matrix (2026-12-04 F1–F5 follow-up)

All commands were run from the repository root. Exit codes are the actual shell statuses.

| # | Command | Exit | Result |
| --- | --- | --- | --- |
| 1 | `bash tests/runner/p9-runner.sh` | `0` | **37 passed, 0 failed**; 0 SKIP as uid `1000`. Log: `/tmp/opencode/close-f1f5-p9.log`. |
| 2 | `bash tests/profiles/p5-structure.sh` | `0` | **31 passed, 0 failed**. Log: `/tmp/opencode/close-f1f5-p5.log`. |
| 3 | `bash tests/run-tests.sh` | `0` | **27 suites discovered, 0 failed, 1398 assertions** (1341 suite total + 57 skills); 0 `[FAIL]`, 0 `SKIP`. Log: `/tmp/opencode/close-f1f5-normal.log`. |
| 4 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **27 suites, 0 failed, 1398 assertions**; 0 `[FAIL]`, 0 `SKIP`. Log: `/tmp/opencode/close-f1f5-minimal.log`. |
| 5 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed**. Log: `/tmp/opencode/close-f1f5-journal.log`. |
| 6 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | No syntax errors. Log: `/tmp/opencode/close-f1f5-syntax.log`. |
| 7 | `bash bin/agentic-init --check` | `0` | `framework integrity PASS`; all config/profile manifests `PASS`. Log: `/tmp/opencode/close-f1f5-check.log`. |
| 8 | Full install into a temp target, then installed `validate-docs.sh` | `0` / `0` | Install exit `0`; validator **10 passed, 0 warnings, 0 failures**. Logs: `/tmp/opencode/close-f1f5-install.log`, `/tmp/opencode/close-f1f5-validator.log`. |
| 9 | `git diff --check` | `0` | No whitespace errors. Log: `/tmp/opencode/close-f1f5-diffcheck.log`. |

### Mutation probes (2026-12-04 F1–F5 follow-up)

| Probe (isolated copy) | Result |
| --- | --- |
| C1: restore pass-on-grep-error in `t_file_lacks` | 36 passed, 1 failed, exit `1` |
| C1/F3: change `t_file_has` error branch to pass | 36 passed, 1 failed, exit `1` |
| C2: exempt `--list` from the empty-discovery check | 35 passed, 2 failed, exit `1` |
| C3/F1: restore the old narrow pattern | 28 passed, 3 failed, exit `1` |
| C3/F1: remove `-i` from the guard | 30 passed, 1 failed, exit `1` |
| C3/F4: make `tests/run-tests.sh` unreadable | 28 passed, 3 failed, exit `1`; guard reports `cannot inspect ... grep exit 2` |
| C3: inject `tests/alpha/one.sh` into the runner | 30 passed, 1 failed, exit `1` |

## Repository state

- `git status --short` shows only the four P2-07 test files plus this log. The npm-packaging commits made after P2-07 (`a4c000f`, `b9872cb`, `eaa0d91`, `befa2b8`) are outside this change and were not modified.
- No production library, CLI, installer, manifest, profile, or framework document was changed by this batch.
- Rollback is a revert of the test-only diff; there is no schema, migration, or installed-state rollback.

## Residual limitations

- PTY tests skip with an explicit notice on systems where `script -qec` is unavailable. In this environment `/usr/bin/script` (util-linux) supports the flag combination, so the interactive tests ran.
- The unwritable-target and unreadable-target checks skip when the suite runs as `root`; this environment runs as uid `1000`, so both ran.
- Only Linux/Bash 5 was exercised. No macOS, BSD, WSL, Windows, or Bash 3.2 claim is made; that remains `P2-08`.
- Public documentation suite/assertion counts are not regenerated here; that remains `P2-06` (`AEF-013`/`AEF-023` scope).
- The structural registry checks in `p3-structure` and `p4-structure` still use `grep -c` as registry smoke counts. `P2-07` did not turn those into behavioral assertions; exact profile counts, `agentic-init --check`, and the installed validator remain the structural gate.
