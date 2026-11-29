# Phase 1 Final Re-Review 2 — Post REV-SYMLINKED-MANIFEST-RECOVERY

**Review date:** 2026-11-29  
**Reviewer role:** Independent Principal Engineer / Application Security Auditor / Software Reliability Engineer  
**Repository:** `/home/anonymous/FAHAD/WEB/PROJECTS/agentic-engineering-framework`  
**Base commit:** `047bc1f71a5f68e95436ea92b89ad85c667be3cb` (`fix(installer): harden crash-safe recovery and Phase 1 fixes`)  
**Reviewed state:** base commit plus the working-tree remediation diff for `REV-SYMLINKED-MANIFEST-RECOVERY` in `lib/installer.sh`, `tests/installer/p3-journal-failclosed.sh`, and `docs/remediation/2026-11-27-phase1-remediation.md`.  
**Review type:** strictly read-only. No source, test, existing documentation, journal, or project state was modified. Only this new report file was created.  
**Source access:** available. `BLOCKED — SOURCE ACCESS UNAVAILABLE` does not apply.

---

## 1. Executive verdict

**Review verdict: APPROVED WITH CONDITIONS**

**Production readiness verdict: NOT READY**

This fresh review did not trust the remediation log or prior claims. The actual validator, pending-state predicate, recovery committed-proof path, CLI dispatch, regression suite, and out-of-tree behavior were inspected and executed directly.

Both Phase 1 acceptance blockers are resolved:

- `REV-JOURNAL-FAILCLOSED`: invalid `status|committed` journals are validated before `install`, `--update`, `--remove`, `--recover`, and `--status` can mutate state.
- `REV-SYMLINKED-MANIFEST-RECOVERY`: a symlinked `.agentic/manifest.json` is now rejected with exit `6` before recovery mutation, including when the symlink target matches `commit_hash`. The committed recovery fast path no longer treats a symlink-target digest as valid proof.

No remaining blocker or regression was found in the reviewed scope. `AEF-P1-R4` through `AEF-P1-R7` remain intact. Focused, full, minimal-environment, installed-validator, syntax, integrity, diff, and independent out-of-tree checks all passed.

Phase 1 closure is ready from an engineering-evidence standpoint, subject to the conditions in Section 9. Production readiness remains separately `NOT READY` because Phase 2 and later audit findings are out of scope, live Claude runtime behavior was not exercised here, and only the current Linux/Bash environment was verified.

---

## 2. Immutability and repository-state attestation

Initial `git status --short` before any review action:

```text
 M docs/remediation/2026-11-27-phase1-remediation.md
 M lib/installer.sh
 M tests/installer/p3-journal-failclosed.sh
?? docs/reviews/2026-11-29-phase1-final-rereview.md
?? project-structure.md
```

The untracked `project-structure.md` predated this review and was not touched.

The two prior review reports remained byte-identical before and after all review commands:

| File | SHA-256 before | SHA-256 after |
|---|---|---|
| `docs/reviews/2026-11-28-phase1-final-approval-review.md` | `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a` | `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a` |
| `docs/reviews/2026-11-29-phase1-final-rereview.md` | `c5ae6258e4f50bf4092b0ec388cff6a12a60495a476212b9ba24e549b5b7102c` | `c5ae6258e4f50bf4092b0ec388cff6a12a60495a476212b9ba24e549b5b7102c` |

Reviewed source/test/documentation hashes were unchanged between the start and end of verification:

| File | SHA-256 |
|---|---|
| `lib/journal.sh` | `17b0b0f24dc8361c6464cd237fbcaac01e4293de77fa39678886100a53ab6559` |
| `lib/installer.sh` | `6c33d9741ca6d379af201b0d1982f22f5ec381b32437cab338f4755741139ea0` |
| `bin/agentic-init` | `a7f8d0f6e706b4e1ecac53d7d275751c30b7f9039e31993759a2adeac1c0c1b5` |
| `tests/installer/p3-journal-failclosed.sh` | `25329bb600784f94f74ae61a0d959dd1dff90c917865581259485ddade15f4c0` |
| `tests/installer/p3-interrupted-install.sh` | `f9db8f296d8e3ebf242c37514a0d1a48b84e2a27ed6e06e33b520e8631ded527` |
| `tests/installer/p3-rollback.sh` | `c9a77b5b79f81d747319e0b3ca15ec1b283db2ad82a39a195f15a43be5a55502` |
| `tests/run-tests.sh` | `03a63111a26ab1bb275085eb46e683ded6adb77bd4c546d5a34c64932da50b0c` |
| `docs/remediation/2026-11-27-phase1-remediation.md` | `bb9c88651c47278903aba33a066531dcef91b59f447074d0c1b91c663d460c0d` |

---

## 3. Source and flow inspection

### 3.1 `lib/journal.sh`

Inspected `ai_transaction_path`, `ai_transaction_pending`, `ai_transaction_state`, `ai_journal_write`, `ai_journal_read_field`, `ai_journal_set_field`, and `ai_journal_remove`.

Verified:

- `ai_transaction_pending()` calls `ai_journal_validate()` first whenever a final journal exists (`lib/journal.sh:23-24`).
- A committed journal is treated as not-pending only with non-empty `commit_hash`, a **regular non-symlinked** `.agentic/manifest.json`, and an exact SHA-256 match (`lib/journal.sh:27-32`).
- `status|committed` without that proof returns `AI_EXIT_VALIDATION` (`lib/journal.sh:35-36`).
- `ai_transaction_state()` propagates validation rather than printing a clean installed state (`lib/journal.sh:47-58`).
- A temp-only interrupted journal write is still detected (`lib/journal.sh:39-43`), and `ai_journal_remove()` removes only the journal and its `.TRANSACTION.tmp.*` files (`lib/journal.sh:122-127`).

### 3.2 `lib/installer.sh` — `ai_journal_validate()`

Inspected `lib/installer.sh:916-1118`. The validator is read-only and now rejects manifest provenance through unsafe paths before any caller mutates state:

```text
manifest="$target/.agentic/manifest.json"
[[ ! -L "$manifest" ]] || invalid
[[ ! -e "$manifest" || -f "$manifest" ]] || invalid
```

This runs immediately after the journal regular/non-symlink and `.agentic` non-symlink checks (`lib/installer.sh:924-944`) and before schema, ID, status, digest format, path containment, `PLAN`, `STATE`, and `HOOKSOURCE` validation (`lib/installer.sh:946-1117`).

The validator still enforces:

- schema `1`, non-empty ID, known statuses;
- blank or 64-hex `commit_hash` / `manifest_hash`;
- `.agentic/backups/<id>` containment for `backup_dir`;
- boolean field values `0|1`;
- safe relative destinations, no `.agentic` escape, no symlink components;
- contained backup paths and valid backup digests;
- action-specific `CREATE`, `REPLACE`, `ORPHAN_REMOVE`, `ORPHAN_STRIP`, and `NOOP` rules;
- `INTEGRATIONS|SKILLS` state records with valid hashes/flags;
- safe hook names and valid hook hashes.

### 3.3 `lib/installer.sh` — `ai_transaction_recover()`

Inspected `lib/installer.sh:1184-1454`.

Verified control-flow order:

1. With no final journal, validation errors are propagated through `ai_transaction_pending()`; only a temp-only journal is cleaned (`1193-1210`).
2. With a final journal, `ai_journal_validate()` runs before any mutation (`1213-1215`).
3. The committed fast path now requires all of the following (`1220-1228`):

```bash
[[ -n "$commit_hash" && -f "$manifest" && ! -L "$manifest" ]]
current_hash="$(ai_hash_file "$manifest" 2>/dev/null || true)"
[[ "$current_hash" == "$commit_hash" ]]
```

Only then may `ai_journal_remove()` run. This directly closes the prior `REV-SYMLINKED-MANIFEST-RECOVERY` gap. A committed journal whose manifest digest does not match returns `AI_EXIT_VALIDATION` without automatic rollback (`1229-1232`).

For pending journals, verified preservation logic remains intact:

- backup hashes are recomputed and recorded digests are honored (`1251-1305`, `1318-1371`);
- user-modified destinations and state files are preserved (`1284-1295`, `1347-1359`);
- missing backups mark recovery incomplete and preserve journal/remaining backups (`1253-1261`, `1321-1329`, `1443-1446`);
- generated manifests are removed only when `manifest_existed=0`, the manifest is non-symlinked, and `manifest_hash` matches exactly; symlinked manifests are preserved as incomplete (`1390-1410`);
- backup directories are removed only when no incomplete records or pending backups remain (`1412-1424`);
- the journal is removed only when `incomplete == 0` (`1426-1429`);
- safe recursive directory cleanup runs only after complete recovery (`1434-1441`).

### 3.4 Recovery helpers, backup restoration, orphan and temp handling

Inspected `ai_recovery_restore_backup()` (`1120-1153`), `ai_recovery_missing_backup_unprocessed()` (`1155-1176`), and `ai_recovery_backups_pending()` (`1178-1182`).

Verified:

- restoration uses `mktemp "$dest_dir/.agentic-recovery.XXXXXX"` in the destination directory, copies with `cp -p`, verifies the temporary copy hash, atomically renames, verifies the destination hash, and clears the temp variable only after rename;
- every failure path preserves the original backup for retry/manual resolution;
- missing backups are accepted only with current-file digest proof, or the legacy `ORPHAN_REMOVE` expected-hash fallback;
- backup directories with remaining files are never removed.

### 3.5 `bin/agentic-init` dispatch

Inspected `bin/agentic-init:322-519`.

- `--status` calls `ai_transaction_state()` and exits `6` on validation error before reading or printing installation details (`322-355`).
- `--recover` calls `ai_transaction_recover()` and propagates the return code (`364-369`).
- `install|update` calls `ai_transaction_pending()` and exits `6` on validation or valid-pending state before planning, manifest/profile validation, dry-run, or `ai_install()` (`371-474`).
- `remove` performs the same transaction gate before manifest validation, dry-run, and `ai_uninstall()` (`476-519`).

No dispatch bypass was found.

### 3.6 Tests and remediation reports

Inspected:

- `tests/installer/p3-journal-failclosed.sh` in full;
- `tests/installer/p3-interrupted-install.sh` malicious-journal, R4, R5, R6, and R7 blocks;
- `tests/installer/p3-rollback.sh`;
- `tests/run-tests.sh` suite registry, which includes `p3-journal-failclosed.sh` at line 20;
- `docs/remediation/2026-11-27-phase1-remediation.md` and both prior review reports.

The focused suite now contains 316 assertions, including committed matching symlink, committed mismatching symlink, pending symlink, regular committed, regular pending, all five CLI paths, symlink-aware snapshots, target-byte preservation, repeated rejected recovery, and repeated successful pending recovery.

`p3-interrupted-install.sh` still contains explicit R4 backup/user-preservation, R5 manifest-provenance, R6 missing-backup, and R7 temp-file tests, including the pre-existing predictable-temp-name collision case.

---

## 4. Required verification checks

### 4.1 Malicious / invalid journals — PASS

Across `install`, `--update`, `--remove`, `--recover`, and `--status`, invalid committed journals exited `6` with zero mutation in both the bundled suite and independent probes. Covered classes:

- schema `999`;
- empty transaction ID;
- missing required `backup_dir`;
- unsafe `../evil` backup path;
- invalid `manifest_hash`;
- committed `commit_hash` mismatch;
- malformed `PLAN` action;
- plus the prior harness coverage of invalid provenance and other malformed records.

Journal, manifest, backups, symlink state, and user files were preserved.

### 4.2 Symlinked manifests — PASS

For committed matching digest, committed mismatching digest, and pending-journal symlink cases across all five CLI paths:

- exit code `6`;
- recursive file/symlink snapshot unchanged;
- journal retained;
- symlink retained and not replaced/deleted;
- symlink target bytes unchanged;
- backup retained;
- user file retained;
- two consecutive rejected `--recover` attempts were identical and consumed nothing.

### 4.3 Valid workflows and R4–R7 — PASS

- Valid committed journals: `status` succeeded without mutation; `recover` cleared only the journal and retained manifest/user files; `install`, `update`, and `remove` completed as expected.
- Valid pending journals: `status` reported `interrupted transaction detected`; `install`, `update`, and `remove` refused with exit `6` and zero mutation; `recover` succeeded, cleared the journal, and was idempotent on a second attempt.
- R4: verified restore before backup deletion; user-modified files and their backups preserved; retries safe.
- R5: manifest deletion still requires non-symlink plus exact hash proof; symlinked/incomplete cases preserved.
- R6: missing backups report incomplete recovery, preserve journal and remaining backups, and do not claim success.
- R7: destination-directory `mktemp`, atomic rename, hash verification, no overwrite/delete of pre-existing temp-name user files, and no leaks.

---

## 5. Exact commands and outputs

All commands were run from the repository root unless the path is absolute. Logs were written only under `/tmp/opencode/` and are not project files.

| Command | Exit | Actual result |
|---|---:|---|
| `bash /tmp/opencode/fresh-rereview-probe.sh > /tmp/opencode/fresh-rereview-probe.log 2>&1` | `0` | `Passed: 376`, `Failed: 0` |
| `bash tests/installer/p3-journal-failclosed.sh > /tmp/opencode/review2-focused.log 2>&1` | `0` | `Passed: 316`, `Failed: 0` |
| `bash tests/run-tests.sh > /tmp/opencode/review2-full.log 2>&1` | `0` | `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1266`, `Failed: 0` |
| `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh > /tmp/opencode/review2-minimal.log 2>&1` | `0` | `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1266`, `Failed: 0` |
| `bash /tmp/opencode/independent-rev-journal-failclosed.sh > /tmp/opencode/review2-independent-old.log 2>&1` | `0` | `Passed: 323`, `Failed: 0` |
| `bash /tmp/opencode/independent-symlink-fix-probe.sh > /tmp/opencode/review2-independent-symlink.log 2>&1` | `0` | `Passed: 151`, `Failed: 0` |
| `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh > /tmp/opencode/review2-bash-n.log 2>&1` | `0` | no output |
| `bash bin/agentic-init --check > /tmp/opencode/review2-check.log 2>&1` | `0` | `[agentic-init] framework integrity PASS (agentic-init 0.1.0)`; `[agentic-init] manifests: config/manifest.json, config/integrations.json, config/detection.json, profiles/*.json PASS` |
| `git diff --check > /tmp/opencode/review2-diff-check.log 2>&1` | `0` | no output |
| Full install to temp target, then `bash "$T/scripts/validate-docs.sh"` | `0` | `Passed: 10`, `Warnings: 0`, `Failures: 0` |
| Same installed validator after changing skill name to `Backend_API` | `1` | `[FAIL] skill name must be lowercase kebab-case: .agents/skills/backend-api/SKILL.md (Backend_API)`; `Passed: 9`, `Warnings: 0`, `Failures: 1` |

The fresh out-of-tree probe was newly written for this review at `/tmp/opencode/fresh-rereview-probe.sh`. It uses the CLI only, creates targets under `/tmp/opencode/fresh-rereview.*`, and does not source repository test helpers. It independently covered 7 invalid-journal classes × 5 CLI paths, 3 symlink classes × 5 CLI paths, repeated rejected recovery, regular committed/pending workflows, an R6 missing-backup case, and repeated valid recovery.

Prior external harnesses were also rerun unchanged for cross-check; the 3 symlink-recovery failures reported in the previous re-review are now passing.

---

## 6. Direct data-preservation reproduction

A fresh committed-journal symlink reproduction was run against a temp target only. The journal `commit_hash` and `manifest_hash` were set to the original regular manifest digest before replacing the manifest with a symlink to a byte-identical target.

Observed output:

```text
--- recover output ---
[agentic-init:error] invalid transaction journal: manifest is a symlink: /tmp/opencode/review2-repro.lqV66V/.agentic/manifest.json
rc=6
snapshot=unchanged
journal=present symlink=present backup=present user_file=present
```

This directly demonstrates that the previously observed `rc=0` plus journal deletion no longer occurs. The manifest symlink, symlink target bytes, journal, backup, and user data were all preserved.

---

## 7. Verified fixes and remaining blockers

| Finding / scope | Status | Evidence |
|---|---|---|
| Original `REV-JOURNAL-FAILCLOSED` | **RESOLVED** | `ai_transaction_pending` validates first; CLI gates exit `6`; focused 316/316; fresh invalid-journal matrix exit `6` with zero mutation |
| `--status` invalid journal propagation | **RESOLVED** | `ai_transaction_state` propagates validation; CLI exits `6`; fresh matrix confirms zero mutation |
| `REV-SYMLINKED-MANIFEST-RECOVERY` | **RESOLVED** | `ai_journal_validate` rejects symlink/non-regular manifest before mutation; recover committed proof adds `! -L`; direct repro exit `6`, snapshot unchanged |
| Malformed PLAN/STATE/path/hash journal records | **RESOLVED in tested paths** | validator source inspection; fresh malformed-PLAN probe; full suite malicious-journal block |
| Valid committed journal workflow | **PASS** | status no mutation; recover clears only journal; install/update/remove proceed |
| Valid pending journal workflow | **PASS** | status interrupted; install/update/remove refuse; recover succeeds and is idempotent |
| R4 backup/user-file preservation | **PASS** | source inspection; `p3-interrupted-install.sh` R4 block; full suite |
| R5 manifest provenance | **PASS** | non-symlink proof now applies in both pending and committed paths; provenance deletion rules intact |
| R6 missing backup handling | **PASS** | source inspection; R6 suite block; fresh missing-backup probe |
| R7 safe temp handling | **PASS** | source inspection; R7 suite block including predictable-name collision |
| Review-report immutability | **PASS** | SHA-256 values unchanged before and after |
| Source/test/docs immutability during review | **PASS** | hashes and `git status` unchanged except this new report |

**Remaining blockers or regressions found in the reviewed scope: none.**

---

## 8. Conditions and limitations

The approval is conditional on the following:

1. The reviewed working-tree diff (`lib/installer.sh`, `tests/installer/p3-journal-failclosed.sh`, and `docs/remediation/2026-11-27-phase1-remediation.md`) must be committed together with this report before Phase 1 is formally closed. This read-only review did not commit anything.
2. Prior review reports must remain immutable; they were not edited to claim approval.
3. This verdict covers Phase 1 and the two named journal/recovery regressions only. Phase 2 was not implemented, planned, or approved during this review.
4. Production deployment is not approved. `NOT READY` remains the separate production verdict.
5. Manifest proof remains digest/type based. `ai_journal_validate` does not semantically parse the full installed manifest JSON beyond recorded digest checks and schema-specific manifest validation elsewhere.
6. Only the current Linux/Bash environment was exercised. No macOS, Windows, WSL, BSD, or Bash 3.2 claim is made. `shellcheck` was not used.
7. Live Claude Code `/context all` and external Agent Skills runtime checks were not available; AEF-002/AEF-005 evidence here is static, test-suite, and installed-validator based.
8. The committed-journal `remove` cases use injected stale-journal fixtures; no remove-flow production behavior was changed.

---

## 9. Phase 1 closure recommendation

**Phase 1 closure is ready, subject to Section 8 conditions.**

The two prior blockers are closed, all required verification checks pass, R4–R7 remain intact, and no fresh blocker or regression was found. Commit the reviewed diff and retain this report; do not infer Phase 2 authorization from this verdict.

---

## 10. Production-readiness verdict

**Production Readiness: NOT READY.**

Phase 2 and later audit findings remain out of scope/unresolved. Live runtime and cross-platform checks were not performed, and this review makes no deployment claim. Phase 1 code verification passing is not equivalent to production readiness.

---

*End of report.*
