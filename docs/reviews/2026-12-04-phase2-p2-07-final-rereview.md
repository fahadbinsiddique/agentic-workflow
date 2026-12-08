# 2026-12-04 Final Independent Re-Review — Phase 2 P2-07 (F1–F5 Closure)

## Verdict

- **Batch verdict:** `APPROVED`
- **Production readiness:** `NOT READY`
- **Commit readiness:** `P2-07` may be committed once this report is included. `P2-02` (`AEF-008` symlink planner) may start next.
- **Review mode:** read-only with respect to source, tests, historical logs, and prior review reports. Nothing was staged or committed, and `P2-02` was not started. This report is the only new file.

## Reviewed state

- Branch: `feat/skills-funnel`
- HEAD: `befa2b88c088e827c9756b29bfc4b8ba26cf0091`
- Modified: `tests/test-lib.sh`, `tests/run-tests.sh`, `tests/runner/p9-runner.sh`, `tests/profiles/p5-structure.sh`, and `docs/remediation/2026-12-02-phase2-p2-07-test-reliability.md`
- Staged: none
- Untracked before this report: none

**Traceability note.** The review request cites `docs/reviews/2026-12-03-phase2-p2-07-rereview.md`, but that file is not present in the working tree or in any git history. The F1–F5 findings were therefore verified against the findings as enumerated in the request, the F1–F5 table in the remediation log, and the preserved evidence under `/tmp/opencode/p207-rereview/`. This is a documentation traceability gap, not a functional failure; this final report supplies the missing closure record. The absent intermediate report was not recreated, because its original content could not be recovered faithfully.

## F1–F5 resolution

| Finding | Implementation | Independent evidence | Status |
| --- | --- | --- | --- |
| **F1** — C3 pattern missed `+`, `@`, spaces, `.SH` | `tests/profiles/p5-structure.sh` uses `suite_path_re='tests/[^/|*<>]+/[^/|*<>]+\.sh'` with `grep -inE`, plus permanent positive and negative probes through the same `suite_path_match` function. | Old narrow regex → **28 passed, 3 failed**, exit `1` (`+`, `@`, space samples). Removing `-i` → **30 passed, 1 failed**, exit `1` (`.SH`). Live samples all matched correctly. | **Closed** |
| **F2** — log overstated C3 closure | Remediation log now separates 2026-12-03 C1–C2 closure from 2026-12-04 F1–F5 completion, labels the historical matrix as historical, and records the exact counts. | Counts independently match: `p9-runner` 37, `p5-structure` 31, full/minimal 1398, journal 316, validator 10. | **Closed** |
| **F3** — no `t_file_has` unreadable-target test | `p9-runner` exercises both `t_file_has` and `t_file_lacks` on a mode-`000` target and requires `[FAIL]` plus `cannot inspect`; root prints a clean `SKIP`. | Mutating `t_file_has`'s error branch to pass → **36 passed, 1 failed**, exit `1`, naming `t_file_has`. The same mutation on `t_file_lacks` → **36/1**. | **Closed** |
| **F4** — C3 guard swallowed `grep` errors | The guard captures `grep` status: `0` → hardcoded path found, `1` → clean, `>1` → fail with `cannot inspect ... grep exit N`. | Unreadable `tests/run-tests.sh` → **28 passed, 3 failed**, exit `1`; the guard reports `cannot inspect tests/run-tests.sh for hardcoded suite paths (grep exit 2: ...)`. | **Closed** |
| **F5** — missing-tests `--list` diagnostic unasserted | `p9-runner` asserts exit `1` and the `missing tests directory` diagnostic for both run and `--list` modes. | Changing the runner diagnostic to `missing tests folder` → **35 passed, 2 failed**, exit `1`; both the run and `--list` diagnostic assertions fail. | **Closed** |

## C1–C3 closure

### C1 — unreadable targets fail closed

`tests/test-lib.sh` distinguishes `grep` exit `0`, `1`, and `>1` in both helpers. A mode-`000` target produces `[FAIL] ... cannot inspect ... grep exit 2` for both `t_file_has` and `t_file_lacks`; a readable present/absent needle still produces the correct PASS/FAIL. The permanent `p9-runner` assertions are mutation-sensitive.

### C2 — run and `--list` both fail closed

`tests/run-tests.sh` checks for an empty discovery set before the `--list` branch. A missing `tests/` directory and an empty discovery set both exit `1` with clear diagnostics in run and `--list` modes. Permanent `p9-runner` coverage exists for missing `tests/`, empty discovery, and failing-suite propagation. Exempting `--list` from the empty check → **35 passed, 2 failed**, exit `1`.

### C3 — fail-closed hardcoded-suite guard

The guard is broader than the original single-string check and fails closed on inspection errors. Its permanent self-tests cover the F1 characters and the legitimate glob, placeholder, one-level, and case-statement forms. Injecting `# tests/alpha/one.sh` into an isolated runner → **30 passed, 1 failed**, exit `1`, with `runner hardcodes suite path(s): ...`.

**Non-blocking limitation:** the guard targets the canonical `tests/<dir>/<suite>.sh` form. Equivalent unusual spellings such as `tests//alpha/one.sh`, `tests/./alpha/one.sh`, or `tests/a/../a/one.sh` are not matched by the one-level component pattern. C3 was recommended hardening rather than a required condition; the stated F1 character classes and canonical form are covered. This is a heuristic regression guard, not a security boundary.

## Verification matrix

All commands were run from the repository root. Logs are under `/tmp/opencode/p207-final-rereview/`.

| # | Command | Exit | Exact result |
| --- | --- | --- | --- |
| 1 | `bash tests/runner/p9-runner.sh` | `0` | **37 passed, 0 failed**, 0 `SKIP` as uid `1000`. Log: `p9.log`. |
| 2 | `bash tests/profiles/p5-structure.sh` | `0` | **31 passed, 0 failed**, 0 `[FAIL]`. Log: `p5.log`. |
| 3 | `bash tests/run-tests.sh` | `0` | **27 suites discovered, 0 failed, 1398 assertions** (1341 suite `Passed:` total + 57 skills), 0 `[FAIL]`, 0 `SKIP`. Log: `normal.log`. |
| 4 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **27 suites, 0 failed, 1398 assertions**, 0 `[FAIL]`, 0 `SKIP`. Log: `minimal.log`. |
| 5 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed**. Log: `journal.log`. |
| 6 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | Empty log; no syntax errors. Log: `syntax.log`. |
| 7 | `bash bin/agentic-init --check` | `0` | `framework integrity PASS (agentic-init 0.1.0)`; `config/manifest.json`, `config/integrations.json`, `config/detection.json`, and `profiles/*.json` `PASS`. Log: `check.log`. |
| 8 | Full install into a temp target, then installed `validate-docs.sh` | `0` / `0` | Install created 80 files, replaced 0, unchanged 0; validator **10 passed, 0 warnings, 0 failures**. Logs: `install.log`, `validator.log`. |
| 9 | `git diff --check` | `0` | Empty log; no whitespace errors. Log: `diffcheck.log`. |

## Independent edge and mutation probes

| Probe (isolated copy) | Exact result |
| --- | --- |
| C1: `t_file_lacks` error branch → pass | 36/1, exit `1`; FAIL names `t_file_lacks` unreadable target |
| F3: `t_file_has` error branch → pass | 36/1, exit `1`; FAIL names `t_file_has` unreadable target |
| C2: `--list` exempted from empty-discovery check | 35/2, exit `1`; exit and diagnostic assertions both fail |
| F5: missing-tests diagnostic text changed | 35/2, exit `1`; run and `--list` diagnostic assertions both fail |
| F1: old narrow regex | 28/3, exit `1`; misses `+`, `@`, space samples |
| F1: `-i` removed | 30/1, exit `1`; misses `.SH` sample |
| F4: unreadable runner | 28/3, exit `1`; guard reports `cannot inspect ... grep exit 2` |
| C3: injected hardcoded suite path | 30/1, exit `1`; guard reports the injected path |
| Static guard probes | Positives (canonical, `+`, `@`, space, `.SH`, dotted names, `$ROOT/...`, suffix, `)`) → exit `0`; negatives (glob, placeholder, one-level, case statement) → exit `1`; unreadable input → exit `2` |
| Direct helper probes | Present/absent/missing cases produce the expected PASS/FAIL; both helpers fail closed on a mode-`000` file |
| Direct runner `--list` probes | Missing `tests/` → exit `1` + `missing tests directory ...`; empty discovery → exit `1` + `no test suites discovered ...` |

## Historical preservation

- `git diff --quiet HEAD -- docs/reviews docs/archive docs/remediation/2026-11-27-phase1-remediation.md` → exit `0`.
- Pre-report SHA-256 values, re-checked after this report was written:
  - `docs/reviews/2026-11-28-phase1-final-approval-review.md`: `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a`
  - `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md`: `4327640d84e2a97a88eb41f06003d9a40aeb2b696a13e2955d1b335526ba2d27`
  - `docs/reviews/2026-11-29-phase1-final-rereview.md`: `c5ae6258e4f50bf4092b0ec388cff6a12a60495a476212b9ba24e549b5b7102c`
  - `docs/reviews/2026-12-02-phase2-p2-07-review.md`: `600a749a5a24d53430bcfe863ac8411c1359044d3fa0d7afc860e233cd78dc62`
  - `docs/archive/2026-11-27-independent-engineering-audit.md`: `7e969e3dde28ad965905311bd4a3461c46eba8d5ab420ab92e964576639d79c3`
  - `docs/remediation/2026-11-27-phase1-remediation.md`: `bb9c88651c47278903aba33a066531dcef91b59f447074d0c1b91c663d460c0d`
- No prior review report or historical Phase 1 log was modified. This new report is an addition under `docs/reviews/`.

## Non-blocking observations

1. The intermediate `docs/reviews/2026-12-03-phase2-p2-07-rereview.md` referenced by the request is absent from the repository and all git history. The final report records the findings and closure; restoring the original intermediate report is a traceability task, not a code or test blocker.
2. The C3 guard does not catch unusual equivalent path spellings outside the canonical `tests/<dir>/<suite>.sh` form, as noted above.
3. The remediation log records `Final re-review pending`; this report resolves that status. The log was intentionally not edited during this read-only review.
4. The p5-structure guard increments `wiring_fail` in addition to the `fail()` counter that controls the exit status. The redundancy is harmless and consistent with the existing suite pattern.

## Final statement

`F1`–`F5` are resolved, the required `C1` and `C2` conditions are fully closed, and the recommended `C3` hardening is implemented and fail-closed. The full, minimal, journal, syntax, integrity, installed-validator, and whitespace checks are green with the exact counts above. Historical review reports and Phase 1 logs are byte-identical to HEAD.

**`P2-07` is approved for commit. `P2-02` (`AEF-008` symlink planner) may start next. Production readiness remains `NOT READY`.**

No commit was made, nothing was staged, and `P2-02` was not started.
