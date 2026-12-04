# 2026-12-04 Remediation Log — Phase 2 P2-02 Symlink Parent (`AEF-008`)

## Scope and status

- **Batch:** Phase 2 `P2-02` only — align `--dry-run` planning with real `install` / `--update` behavior when a destination parent directory traverses a symlink.
- **Completed:** plan-time hard-conflict detection, dedicated regression coverage, the full verification matrix below, and closure of review conditions `C1` and `C2`.
- **Independent review:** `APPROVED WITH CONDITIONS` in `docs/reviews/2026-12-04-phase2-p2-02-review.md`. The required `C1` and recommended `C2` test additions are implemented below; independent re-review is pending.
- **Production readiness:** `NOT READY`.
- **Repository state:** changes are uncommitted and unstaged. `P2-01` and the other Phase 2 batches were not started.
- **Historical records:** `docs/archive/*`, `docs/reviews/*`, and `docs/remediation/2026-11-27-phase1-remediation.md` were not modified. The review report itself remains unchanged.

## Finding and root cause

`AEF-008`: a destination such as `docs/TASKS.md` under a symlinked `docs/` directory was planned as `CREATE` (or `REPLACE`/`NOOP`) because `ai_plan_install` checked only whether the final destination was a symlink. Real apply then refused in `ai_ensure_parent` after the transaction journal and `.agentic` directory had been created.

Pre-fix reproduction on the same fixture:

- `--dry-run`: exit `0`, planned `CREATE docs/TASKS.md`.
- Real install: exit `1`, `symlink in destination path: docs`, and `.agentic` was left behind after rollback.
- Outside symlink target: no files were written in the probe, but the safe-plan contract was broken.

## Implementation

### `lib/installer.sh`

- Added `ai_parent_path_has_symlink`, which checks every parent component of a destination while leaving the target root and the final component to their existing handling.
- `ai_plan_install` now records `CONFLICT_HARD ... reason: symlink in destination path` before the managed-block merge and before any `CREATE`/`REPLACE`/`NOOP` decision. `--force` cannot bypass this hard conflict.
- `ai_plan_update_orphans` and `ai_plan_remove` already rejected a symlink anywhere in a recorded path; their behavior is unchanged.
- No changes were made to `ai_journal_validate`, `REV-JOURNAL-FAILCLOSED`, `REV-SYMLINKED-MANIFEST-RECOVERY`, backup containment, hook handling, or the existing soft-conflict reason for a final destination symlink.

### `tests/installer/p8-symlink-parent.sh` (new)

The suite covers:

- Fresh install with `docs -> outside`: `--dry-run`, real install, and `--force` all exit `5` with identical `CONFLICT_HARD` records and reasons; snapshots of the target and the symlink target are unchanged; no `.agentic`, journal, or backup is created.
- `--update` after replacing the installed `docs/` directory with a symlink: dry-run and real update both exit `5`, report identical hard conflicts, and leave the target, installed manifest, and outside directory unchanged; `--force` cannot bypass it.
- **C1:** a higher-level ancestor `.agents -> outside` with `--profile core` and destinations such as `.agents/skills/README.md`: dry-run, real install, and `--force` all exit `5`, report `CONFLICT_HARD` with `symlink in destination path`, leave the target and outside directory byte-identical, and create no `.agentic`.
- **C2:** an `--update` fixture where `docs/TASKS.md` and `docs/PROJECT_PROFILE.md` already exist in the outside directory behind `docs -> outside`: dry-run, real update, and `--update --force` all exit `5` with identical hard conflicts, and leave the target, outside files, and installed manifest unchanged.
- Orphan reconciliation after a full-to-core profile change with `.github` replaced by a symlink: dry-run and real update both exit `5` on `symlink in recorded path`; no orphan is removed and no outside file is touched; `--force` cannot bypass it.
- A final-file symlink keeps its existing soft `destination is a symlink` conflict; a symlinked `.agentic` fails closed; a regular non-symlink tree installs normally.

The suite reports **102 passed, 0 failed**. Against an isolated pre-fix copy of `HEAD` (with only the expanded test file added), it reports **67 passed, 35 failed**, exit `1`; the original 64-assertion version reported **48 passed, 16 failed**. The mutation probe under "C1/C2 closure evidence" reduces `ai_parent_path_has_symlink` to an immediate-parent check and fails 12 C1 assertions (dry-run `0`, real `1`); restoring the helper returns **102 passed, 0 failed**.

## C1/C2 closure evidence

### C1 mutation probe

The permanent C1 fixture uses `.agents -> outside` and `--profile core`; the planned destinations are multiple levels below the symlink (for example `.agents/skills/README.md`).

An isolated copy of the current tree was created with `git archive HEAD`, then the working-tree `lib/installer.sh` and expanded suite were copied in. The helper was reduced from `ai_recorded_path_has_symlink "$target" "$parent"` to `[[ -L "$target/$parent" ]]`. Result: **90 passed, 12 failed**, exit `1`; all 12 failures are C1 assertions, including dry-run `0` versus real `1`. The copy's helper was then restored from the unchanged original; result: **102 passed, 0 failed**. The real `lib/installer.sh` hash was `ce956a19e2172948f90766ef29afdb73ffe667fafcbe1b26cfb559d3aacf607c` before and after; it was never mutated.

### C2 existing destination

The C2 fixture installs minimal, replaces `docs/` with `docs -> outside`, and places existing `TASKS.md` and `PROJECT_PROFILE.md` in the outside directory. Dry-run, real update, and `--update --force` all exit `5`, report identical `CONFLICT_HARD` records for `docs/TASKS.md` and `docs/PROJECT_PROFILE.md`, and leave the target snapshot, outside snapshot, and installed manifest hash unchanged.

## Verification matrix

All commands were run from the repository root on 2026-12-04. Logs are under `/tmp/opencode/p202-c1c2-matrix/`.

| # | Command | Exit | Exact result |
| --- | --- | --- | --- |
| 1 | `bash tests/run-tests.sh` | `0` | **28 suites discovered, 0 failed, 1500 assertions** (1443 suite `Passed:` total + 57 skills), 0 `[FAIL]`, 0 `SKIP`. Log: `normal.log`. |
| 2 | `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | `0` | **28 suites, 0 failed, 1500 assertions** (1443 + 57), 0 `[FAIL]`, 0 `SKIP`. Log: `minimal.log`. |
| 3 | `bash tests/installer/p3-journal-failclosed.sh` | `0` | **316 passed, 0 failed**. Log: `journal.log`. |
| 4 | `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | `0` | Empty log; no syntax errors. Log: `syntax.log`. |
| 5 | `bash bin/agentic-init --check` | `0` | `framework integrity PASS (agentic-init 0.1.0)`; `config/manifest.json`, `config/integrations.json`, `config/detection.json`, and `profiles/*.json` `PASS`. Log: `check.log`. |
| 6 | Isolated full install, then installed `validate-docs.sh` | `0` / `0` | Install created 80 files, replaced 0, unchanged 0; validator **10 passed, 0 warnings, 0 failures**. Logs: `install.log`, `validator.log`. |
| 7 | `git diff --check` | `0` | Empty log; no whitespace errors. Log: `diffcheck.log`. |
| 8 | `bash tests/installer/p8-symlink-parent.sh` | `0` | **102 passed, 0 failed**. Log: `symlink-suite.log`. |
| 9 | Isolated immediate-parent-only mutation, then restore | `1` / `0` | Mutated helper: **90 passed, 12 failed**, all 12 C1 failures (dry-run `0`, real `1`). Restored helper: **102 passed, 0 failed**. Original `lib/installer.sh` hash unchanged. Logs: `mutation.log`, `restored.log`. |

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

# 8. P2-02 regression suite
bash tests/installer/p8-symlink-parent.sh

# 9. C1 mutation probe (isolated copy; the real installer is not modified)
MUT="$(mktemp -d /tmp/opencode/p202-mutation.XXXXXX)"
git archive HEAD | tar -x -C "$MUT"
cp lib/installer.sh "$MUT/lib/installer.sh"
cp tests/installer/p8-symlink-parent.sh "$MUT/tests/installer/p8-symlink-parent.sh"
python3 - "$MUT/lib/installer.sh" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '  ai_recorded_path_has_symlink "$target" "$parent"\n'
new = '  [[ -L "$target/$parent" ]]\n'
assert s.count(old) == 1
open(p, 'w').write(s.replace(old, new))
PY
(cd "$MUT" && bash tests/installer/p8-symlink-parent.sh)  # expect 90 passed, 12 failed
cp lib/installer.sh "$MUT/lib/installer.sh"
(cd "$MUT" && bash tests/installer/p8-symlink-parent.sh)  # expect 102 passed, 0 failed
rm -rf "$MUT"
```

## Behavior preserved

Targeted regression runs after the change:

| Suite | Result |
| --- | --- |
| `tests/installer/p8-symlink-parent.sh` | 102 passed, 0 failed |
| `tests/installer/p3-install.sh` | 47 passed, 0 failed |
| `tests/installer/p8-targets.sh` | 29 passed, 0 failed |
| `tests/installer/p8-existing-files.sh` | 31 passed, 0 failed |
| `tests/installer/p9-failure-paths.sh` | 28 passed, 0 failed |
| `tests/installer/p3-journal-failclosed.sh` | 316 passed, 0 failed |

The symlinked target-root case in `p8-targets.sh` still succeeds and the symlink remains a symlink. No test was deleted, skipped, or weakened.

## Notes

- `docs/INSTALL.md` and `docs/PROFILES.md` already state that symlinked path components are hard conflicts that `--force` cannot bypass; the implementation now matches that documented contract, so no user-facing docs rewrite was required.
- The existing `--dry-run --force` reporting nuance for soft conflicts belongs to `P2-01` and was intentionally not changed.
- Review conditions `C1` and `C2` are closed by the permanent fixtures above; independent re-review is required before committing or starting `P2-01`. This batch stops here. No commit was made, nothing was staged, and `P2-01` was not started.
