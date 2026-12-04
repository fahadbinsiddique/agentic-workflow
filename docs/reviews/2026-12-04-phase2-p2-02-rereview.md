# 2026-12-04 Independent Re-Review — Phase 2 P2-02 Condition Closure (C1/C2)

## Verdict

- **Batch verdict:** `APPROVED`
- **Production readiness:** `NOT READY`
- **Clearance:** `P2-02` is cleared to commit. `P2-01` (`AEF-006`, `AEF-007`, `AEF-019`, `AEF-024`) may start next.
- **Review type:** strictly read-only. Only this report was added; source, tests, the P2-02 remediation log, prior reviews, and historical logs were not modified. Nothing was staged or committed, and `P2-01` was not started.

## Reviewed state

- Branch: `feat/skills-funnel`
- HEAD: `b224e77` — `test(harness): close P2-07 F1-F5 review findings`
- P2-02 changes: `lib/installer.sh` (+18 lines), `tests/installer/p8-symlink-parent.sh` (new, 102 assertions), and `docs/remediation/2026-12-04-phase2-p2-02-symlink-planner.md` (new).
- Prior review: `docs/reviews/2026-12-04-phase2-p2-02-review.md`, hash `befb7f08036d46f2146ee2abe7d4fc164377772e437cdaf016d52f57e9a1a9a3`, unchanged.
- `lib/installer.sh` hash `ce956a19e2172948f90766ef29afdb73ffe667fafcbe1b26cfb559d3aacf607c`, unchanged from the verified P2-02 fix.
- Staged: none. Nothing committed before or during this review.

## C1/C2 closure assessment

### C1 — Higher-level ancestor symlink (resolved)

The permanent fixture uses `.agents -> outside` with `--profile core` and destinations multiple levels below the symlink (for example `.agents/skills/README.md`). Dry-run, real install, and `--force` all exit `5`, report `CONFLICT_HARD` with `symlink in destination path`, create no `.agentic`, and leave the target and outside snapshots unchanged.

Mutation proof in an isolated copy (tracked files untouched): reducing `ai_parent_path_has_symlink` to `[[ -L "$target/$parent" ]]` produces **90 passed, 12 failed**, exit `1`; all 12 failures are C1 assertions, including dry-run `0` vs real `1`. Restoring the helper returns **102 passed, 0 failed**. The original `lib/installer.sh` hash was `ce956a19e2172948f90766ef29afdb73ffe667fafcbe1b26cfb559d3aacf607c` before and after.

### C2 — Existing destination under symlinked parent during `--update` (resolved)

The permanent fixture installs minimal, replaces `docs/` with `docs -> outside`, and places existing `TASKS.md` and `PROJECT_PROFILE.md` in the outside directory. Dry-run, real update, and `--update --force` all exit `5` with identical `CONFLICT_HARD` records; the target snapshot, outside snapshot, and installed manifest hash are unchanged.

## Verification matrix

| # | Command | Exit | Exact result |
| --- | --- | --- | --- |
| 1 | `bash tests/installer/p8-symlink-parent.sh` | `0` | **102 passed, 0 failed** |
| 2 | `bash tests/run-tests.sh` | `0` | **28 suites discovered, 0 failed, 1,500 assertions** (1,443 suite `Passed:` total + 57 skills), 0 `[FAIL]`, 0 `SKIP` |
| 3 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **28 suites discovered, 0 failed, 1,500 assertions** (1,443 suite `Passed:` total + 57 skills), 0 `[FAIL]`, 0 `SKIP` |
| 4 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed** |
| 5 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | empty log, no syntax errors |
| 6 | `bash bin/agentic-init --check` | `0` | framework integrity `PASS`; all config/profile manifests `PASS` |
| 7 | Isolated full install + installed `validate-docs.sh` | `0` / `0` | 80 files created; validator 10 passed, 0 warnings, 0 failures |
| 8 | `git diff --check` | `0` | empty log, no whitespace errors |
| 9 | Isolated immediate-parent-only mutation, then restore | `1` / `0` | Mutated **90/12**, restored **102/0**, original installer hash unchanged |
| 10 | Expanded suite against pre-fix HEAD | `1` | **67 passed, 35 failed** |

Logs: `/tmp/opencode/p202-rereview/` (`p8-symlink-parent.log`, `normal.log`, `minimal.log`, `journal.log`, `syntax.log`, `check.log`, `install.log`, `validator.log`, `diffcheck.log`, `mutation.log`, `restored.log`, `prefix-suite.log`).

## Historical preservation

All pre-existing review reports, the audit archive, and the Phase 1 remediation log are byte-identical to the baseline:

- `docs/reviews/2026-11-28-phase1-final-approval-review.md` — `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a`
- `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md` — `4327640d84e2a97a88eb41f06003d9a40aeb2b696a13e2955d1b335526ba2d27`
- `docs/reviews/2026-11-29-phase1-final-rereview.md` — `c5ae6258e4f50bf4092b0ec388cff6a12a60495a476212b9ba24e549b5b7102c`
- `docs/reviews/2026-12-02-phase2-p2-07-review.md` — `600a749a5a24d53430bcfe863ac8411c1359044d3fa0d7afc860e233cd78dc62`
- `docs/reviews/2026-12-04-phase2-p2-07-final-rereview.md` — `6565303d9796db8d65a619d788da1d5870ec68a7abfd952e2f1bf18206bea17d`
- `docs/reviews/2026-12-04-phase2-p2-02-review.md` — `befb7f08036d46f2146ee2abe7d4fc164377772e437cdaf016d52f57e9a1a9a3`
- `docs/archive/2026-11-27-independent-engineering-audit.md` — `7e969e3dde28ad965905311bd4a3461c46eba8d5ab420ab92e964576639d79c3`
- `docs/remediation/2026-11-27-phase1-remediation.md` — `bb9c88651c47278903aba33a066531dcef91b59f447074d0c1b91c663d460c0d`

`git diff --quiet HEAD -- docs/reviews docs/archive docs/remediation/2026-11-27-phase1-remediation.md` exited `0`. The prior P2-02 review report hash remains `befb7f08036d46f2146ee2abe7d4fc164377772e437cdaf016d52f57e9a1a9a3`. This report is the only addition under `docs/reviews`. No commit or stage occurred.

## Findings

No blocking findings or conditions. C1 and C2 are both permanently covered and independently verified. The existing `--dry-run --force` warning nuance for hard conflicts remains `P2-01` scope and is not a P2-02 defect.

## Final statement

`P2-02` closes `AEF-008` with plan-time hard conflicts, real apply refusal, force resistance, and orphan resistance in agreement, and no mutation through a symlinked parent. C1 and C2 are resolved. The full matrix is green and the Phase 1 journal protections remain intact.

**`P2-02` is cleared to commit. `P2-01` (`AEF-006`, `AEF-007`, `AEF-019`, `AEF-024`) may start next. Production readiness remains `NOT READY`.**

No source, test, remediation, historical, or prior-review file was modified by this review; no commit was made and nothing was staged.
