# Phase 1 Final Re-Review — REV-JOURNAL-FAILCLOSED

**Review date:** 2026-11-29  
**Reviewer role:** Independent Principal Engineer / Application Security Auditor / Software Reliability Engineer  
**Repository:** `/home/anonymous/FAHAD/WEB/PROJECTS/agentic-engineering-framework`  
**Reviewed commit:** `047bc1f71a5f68e95436ea92b89ad85c667be3cb` (`fix(installer): harden crash-safe recovery and Phase 1 fixes`)  
**Review type:** read-only re-review; no source, test, existing documentation, journal, or project state was modified. This separate report was created as required.  
**Original report preserved:** `docs/reviews/2026-11-28-phase1-final-approval-review.md`, SHA-256 `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a` before and after this review.

---

## 1. Executive verdict

**Review verdict: NOT APPROVED**

**Production readiness: NOT READY**

Source access was available and evidence is complete for the scoped review. The originally reported `REV-JOURNAL-FAILCLOSED` vector — malformed `status|committed` journals reaching `install`, `--update`, `--remove`, and `--status` before validation — is genuinely fixed. The bundled `p3-journal-failclosed.sh` suite passes all 110 assertions, the full suite passes 25/25 suites with 1060 summed assertions, and independent probes confirmed nonzero exit with zero mutation for invalid schema, empty ID, missing fields, unsafe backup paths, malformed hash fields, malformed PLAN/STATE records, and digest mismatch on all five relevant CLI paths.

However, a new fail-closed gap remains in the same safety boundary. `--recover` accepts a committed journal whose `.agentic/manifest.json` is a symlink pointing to a file with the recorded SHA-256, exits `0`, and deletes the transaction journal. `install`, `--update`, `--remove`, and `--status` correctly reject that same symlinked-manifest state with exit `6`; only the committed recovery fast path is inconsistent. The observed mutation is journal deletion rather than manifest, backup, or user-file deletion, but it violates the required “invalid journal → nonzero exit, no journal deletion” behavior and contradicts the documented proof rule that committed status requires a **non-symlinked** manifest.

Because a critical fail-closed path is not fully resolved, Phase 1 closure is not recommended and the production-readiness verdict remains separately `NOT READY`. Phase 2 was not started.

---

## 2. Source files inspected

All files were inspected at reviewed commit `047bc1f` / working-tree state before this new report was added.

| File | SHA-256 | Inspection scope |
|---|---|---|
| `lib/journal.sh` | `17b0b0f24dc8361c6464cd237fbcaac01e4293de77fa39678886100a53ab6559` | Full file; `ai_transaction_pending`, `ai_transaction_state`, journal read/write/remove |
| `lib/installer.sh` | `27a9b19077ac9cafbedd3a2172e18523dd3060f6d12056816d5f2819856638e2` | `ai_journal_validate`, `ai_recovery_restore_backup`, `ai_recovery_missing_backup_unprocessed`, `ai_transaction_recover`, manifest provenance and cleanup paths |
| `bin/agentic-init` | `a7f8d0f6e706b4e1ecac53d7d275751c30b7f9039e31993759a2adeac1c0c1b5` | CLI dispatch for `status`, `recover`, `install`, `update`, `remove`; action exclusivity and exit mapping |
| `tests/installer/p3-journal-failclosed.sh` | `ffb724bcf30e075b2a005f1544a3e3b579b1dd9aea132676f863948ce671018e` | Full file; all 110 assertion paths |
| `tests/run-tests.sh` | `03a63111a26ab1bb275085eb46e683ded6adb77bd4c546d5a34c64932da50b0c` | Suite registry and aggregator logic |
| `docs/remediation/2026-11-27-phase1-remediation.md` | `e894954e04ca604dd68192daf6cc09472d1e730c6b43030c024bca859465c982` | `REV-JOURNAL-FAILCLOSED` remediation and claimed evidence |
| `docs/reviews/2026-11-28-phase1-final-approval-review.md` | `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a` | Original blocker, decision, and production-readiness sections |

Supporting files inspected during control-flow tracing: `lib/common.sh` (`AI_EXIT_VALIDATION=6`, `ai_hash_file`), `tests/installer/p3-interrupted-install.sh`, `tests/installer/p3-rollback.sh`, `lib/manifest.sh`, and `docs/CLI.md`/`docs/INSTALL.md` for documented recovery behavior.

---

## 3. Actual control-flow findings

### 3.1 CLI dispatch

- **`--status`**: `bin/agentic-init:322-355` calls `ai_transaction_state "$TARGET"`. If that returns `AI_EXIT_VALIDATION`, the CLI errors and exits `6` before reading or printing installation details.
- **`--recover`**: `bin/agentic-init:364-369` calls `ai_transaction_recover "$TARGET"` and propagates its return code.
- **`install|update`**: `bin/agentic-init:371-474` calls `ai_transaction_pending "$TARGET"` at lines 373-374. Validation errors exit `6` at 375-378; a valid pending journal exits `6` at 379-382. Only after those checks does the CLI plan, validate profiles/manifest, dry-run, and call `ai_install`.
- **`remove`**: `bin/agentic-init:476-520` performs the same transaction gate at 478-487 before manifest validation, dry-run planning, and `ai_uninstall`.

The original bypass is therefore closed at the CLI layer: no install/update/remove planning or mutation is reached when `ai_transaction_pending` reports validation or pending.

### 3.2 `ai_transaction_pending` and `ai_transaction_state`

`lib/journal.sh:20-45`:

- If a journal exists, `ai_journal_validate "$target"` is called **first**; any failure is mapped to `AI_EXIT_VALIDATION`.
- `status|committed` is no longer accepted by status alone. The journal is treated as not-pending only when `commit_hash` is non-empty, `.agentic/manifest.json` is a regular file and **not a symlink**, and `ai_hash_file` equals `commit_hash`.
- A committed journal without that proof returns `AI_EXIT_VALIDATION`.
- If no final journal exists but a `.TRANSACTION.tmp.*` file does, the transaction is reported pending.

`lib/journal.sh:47-58` propagates validation from `ai_transaction_pending` through `ai_transaction_state`, which is what `--status` consumes.

### 3.3 `ai_journal_validate`

`lib/installer.sh:919-1106` validates before mutation:

- journal is a regular non-symlink file; `.agentic` is not a symlink;
- schema equals `AI_JOURNAL_SCHEMA`, transaction ID is non-empty, status is one of `prepared|applying|committed`;
- `commit_hash` and `manifest_hash` are blank or 64-hex SHA-256 digests;
- `backup_dir` matches `.agentic/backups/<id>` and is contained within the target;
- boolean metadata fields are `0` or `1`;
- `PLAN` records have no extra fields, valid digest forms, known actions, safe relative destinations, no `.agentic` escape, no symlink components, and contained backup paths;
- `STATE` records permit only `INTEGRATIONS|SKILLS`, valid `created` flags, hashes, backup digests, and contained state backups;
- `HOOKSOURCE` records have safe hook names and valid hashes.

This is a full pre-mutation journal-shape and path-containment validation. It does **not** itself verify that `.agentic/manifest.json` is a regular non-symlink file. That proof is applied by `ai_transaction_pending`, but is missing from the committed fast path of `ai_transaction_recover`.

### 3.4 `ai_transaction_recover`

`lib/installer.sh:1175-1442`:

- With no final journal, `ai_transaction_pending` is called at 1182-1188; validation errors are propagated, and only an interrupted temporary journal write is cleaned.
- With a final journal, `ai_journal_validate "$target"` runs at 1201-1203 before any rollback write.
- The committed fast path is at 1205-1216. It reads `commit_hash` and `manifest_hash`, then accepts the transaction as committed when `[[ -n "$commit_hash" && -f "$manifest" ]]` and the manifest hash matches. It does **not** include `! -L "$manifest"`. It then calls `ai_journal_remove` and returns `0`.
- For pending journals, PLAN/STATE/HOOKSOURCE rollback verifies backup digests, preserves user-modified files, preserves backups on failures, requires manifest provenance before deleting a generated manifest, and only removes the journal/backups when `incomplete == 0`.

The committed fast path is the one remaining control-flow defect. It is inconsistent with `ai_transaction_pending:28` and with the remediation statement at `docs/remediation/2026-11-27-phase1-remediation.md:262`, which explicitly requires a non-symlinked manifest for committed proof.

### 3.5 Recovery integrity helpers

- `ai_recovery_restore_backup` (`lib/installer.sh:1111-1141`) uses `mktemp "$dest_dir/.agentic-recovery.XXXXXX"`, copies with `cp -p`, verifies the copy hash, atomically renames, verifies the destination hash, and clears its local temp variable only after the rename. It preserves backups on every failure.
- `ai_recovery_missing_backup_unprocessed` (`1147-1164`) accepts a missing backup only with current-file digest proof (or the legacy `ORPHAN_REMOVE` expected-hash fallback); otherwise recovery is incomplete.
- Manifest deletion (`1378-1398`) requires `manifest_existed=0`, a non-symlinked manifest, recorded `manifest_hash`, and exact current hash; symlinked manifests are preserved with incomplete recovery.
- Journal cleanup occurs at `1414-1417` only when no incomplete records remain.
- No changes to R4-R7 were observed beyond the committed remediation itself.

---

## 4. Security and data-preservation assessment

### 4.1 Invalid journal handling

| Case | `install` | `--update` | `--remove` | `--recover` | `--status` | Assessment |
|---|---|---|---|---|---|---|
| Invalid schema version (`999`) | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Empty transaction ID | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Missing required field | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Unsafe/invalid backup path | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Invalid `manifest_hash` format | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Invalid or mismatched `commit_hash` | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| Malformed PLAN/STATE record | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | exit 6, no mutation | PASS |
| **Symlinked manifest, committed journal with matching digest** | exit 6 | exit 6 | exit 6 | **exit 0; journal deleted** | exit 6 | **FAIL — new blocker** |

“No mutation” above means the independent harness compared full recursive file/symlink snapshots before and after each operation, including file contents and symlink targets. Journal, manifest, existing backup directory contents, and user files were retained in every passing case. In the failing symlink case, the manifest symlink, its target, the existing backup, and the user file were retained; only the journal was wrongly deleted.

### 4.2 Fail-closed behavior

For the invalid classes exercised by the bundled suite and the independent harness, all five CLI operations returned exit `6` and performed no installation, removal, journal deletion, manifest deletion, backup deletion, or user-file mutation.

The symlinked-manifest committed case does not satisfy the required fail-closed behavior for `--recover`: it returns exit `0` and deletes the journal. This is categorized as **Critical/High for Phase 1 acceptance** because it is a fail-closed gate on an untrusted persistent journal, even though no external-path deletion or user-data loss was observed in this specific reproduction.

### 4.3 Valid journal behavior

- Valid committed journal: `--status` succeeds with no mutation; `--recover` clears only the journal and retains the manifest and user file; `--update` proceeds and leaves no stale transaction journal; `--remove` proceeds and removes the generated installation manifest. Legitimate committed workflows were not broken.
- Valid pending journal: `--status` reports `interrupted transaction detected`; `install`, `--update`, and `--remove` all refuse with exit `6` and zero mutation; `--recover` completes, clears the journal, and retains the user file.

### 4.4 Recovery integrity: R4-R7

- **R4 — verified restore before backup deletion / user-modified preservation:** verified by source inspection and full-suite `p3-interrupted-install.sh` / `p3-rollback.sh` results; no regression observed in independent probes.
- **R5 — manifest provenance:** the non-symlink deletion guard remains intact, but the committed recovery fast path does not require a non-symlinked manifest before accepting commit proof. **Partial regression in the scoped fail-closed objective.**
- **R6 — missing backups:** source path preserves the journal and remaining backups and reports incomplete recovery; no regression observed.
- **R7 — safe temp handling:** `mktemp` in the destination directory with same-directory atomic rename remains in place; full suite passes.

---

## 5. Regression test results

### 5.1 Bundled `p3-journal-failclosed.sh` inspection

The 110 assertions are real and were counted from source:

- `run_invalid_case` at lines 46-95: 5 invalid committed-journal categories × 4 operations × 5 assertions = 100 assertions (exit 6, identical snapshot, journal retained, manifest retained, user file retained).
- Valid committed block at 97-122: 6 assertions.
- Valid pending block at 124-134: 4 assertions.
- Summary at 136-138: prints `Passed`/`Failed` and exits nonzero on failure.

Coverage gap: the suite does **not** include symlinked manifests, invalid/mismatched `commit_hash`, malformed PLAN/STATE records, or `--status` on invalid committed journals. Those paths were therefore independently probed outside the repository.

### 5.2 Commands and actual results

All commands were run from the repository root unless noted. Logs were written under `/tmp/opencode/` and are not project files.

| Command | Exit | Actual result |
|---|---:|---|
| `bash tests/installer/p3-journal-failclosed.sh` | 0 | `Passed: 110`, `Failed: 0` |
| `bash tests/run-tests.sh` | 0 | `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1060`, `Failed: 0` |
| `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` | 0 | `Suites run: 25`, `Suites failed: 0` |
| `bash /tmp/opencode/independent-rev-journal-failclosed.sh` | 1 | `Passed: 320`, `Failed: 3`; all 3 failures were symlinked-manifest + `--recover` |
| `bash /tmp/opencode/rev-symlink-repro.sh` | 0 | Demonstrated observed behavior: `rc=0`, journal cleared, symlink retained (harness exit 0 means the reproduction ran, not that behavior passed) |
| `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` | 0 | No output; clean |
| `bash bin/agentic-init --check` | 0 | `framework integrity PASS (agentic-init 0.1.0)`; registries/profiles PASS |
| `git diff --check` | 0 | No output; clean before this new untracked report |

Symlink reproduction output:

```text
before: journal=present manifest_symlink=yes
rc=0
[agentic-init] recovery: transaction was atomically committed; journal cleared
after: journal=absent manifest_symlink=yes backup=present user_file=present
```

The independent harness created installed targets in `/tmp` only, injected journals, and exercised all five operations for ten invalid classes plus valid committed and valid pending cases. The focused and full suites use their own temporary targets. No destructive command was run against the repository.

---

## 6. Remaining risks and limitations

1. **Open blocker:** `--recover` committed fast path omits the non-symlink manifest proof that `ai_transaction_pending` enforces. A committed journal with a symlinked manifest whose target matches `commit_hash` exits `0` and deletes the journal.
2. **Coverage gap:** the committed regression suite does not test symlinked manifests, commit-hash mismatch/exact digest mismatch, malformed PLAN/STATE records, or invalid-journal `--status`. The independent harness covered these but is external to the repository and read-only.
3. `ai_journal_validate` validates journal shape, path containment, symlink components, and digest formats. It does not parse the full installed manifest JSON semantically; committed proof remains digest-based.
4. Only the current Linux/Bash environment was exercised. No macOS, Windows, WSL, BSD, or Bash 3.2 compatibility claim is made. `shellcheck` was not used.
5. Original Phase 2 and later audit items remain out of scope and untouched; this re-review is not a production-readiness assessment beyond the separate verdict above.
6. The untracked `project-structure.md` file was present before the review and was not touched.

---

## 7. Finding-by-finding status

| Finding / scope | Status | Evidence |
|---|---|---|
| Original `REV-JOURNAL-FAILCLOSED`: invalid `status|committed` schema/ID/field/path/hash bypass into `install`/`update`/`remove` | **Resolved for tested vectors** | `ai_transaction_pending` validates first; CLI gates exit 6; focused 110/110; independent invalid cases all exit 6 with zero mutation |
| `--status` invalid journal propagation | **PASS** | `ai_transaction_state` propagates `AI_EXIT_VALIDATION`; CLI exits 6; independent cases confirm no mutation |
| New scoped finding: symlinked manifest + committed journal + matching digest via `--recover` | **OPEN — blocker** | `lib/installer.sh:1205-1216` lacks `! -L "$manifest"`; independent repro exit 0 + journal deleted; harness failures 3/3 in this path |
| `ai_journal_validate` full shape/path/digest validation before rollback | **PASS** | `lib/installer.sh:919-1106`; independent invalid PLAN/STATE/hash/path cases exit 6 |
| Valid committed journal workflow | **PASS** | status succeeds; recover clears only journal; update/remove proceed in independent probes |
| Valid pending journal workflow | **PASS** | status reports interrupted; install/update/remove refuse with exit 6 and no mutation; recovery succeeds |
| R4 backup/user-file preservation | **PASS in tested paths** | source inspection; full suite; independent snapshots |
| R5 manifest provenance | **PARTIAL** | non-symlink delete guard intact; committed recovery symlink proof gap open |
| R6 missing backup handling | **PASS in tested paths** | source inspection; full suite |
| R7 temp-file handling | **PASS** | source inspection; full suite |
| Bundled regression suite adequacy for the whole scoped objective | **PARTIAL** | 110/110 pass, but symlink and several independent negative cases are absent from suite |

Required remediation before re-approval:

1. Make `ai_transaction_recover` use the same committed-proof predicate as `ai_transaction_pending`: require non-empty `commit_hash`, a regular **non-symlinked** `.agentic/manifest.json`, and exact SHA-256 match before treating the transaction as committed. A symlinked manifest should fail closed with exit `6` and preserve the journal.
2. Add committed-journal symlink cases to `tests/installer/p3-journal-failclosed.sh` for `install`, `--update`, `--remove`, `--recover`, and `--status`, asserting exit 6 and unchanged snapshots.
3. Consider adding the independently covered invalid commit hash and malformed PLAN/STATE cases to the committed suite.
4. Re-run the focused suite, full suite, minimal-environment suite, and an independent re-review. No source fix was applied in this review.

---

## 8. Phase 1 approval recommendation

**Do not close Phase 1.**

Do not recommend Phase 1 approval under the final decision rule because a critical fail-closed path remains unverified-in-pass and actually observed failing. The original reported blocker is substantially fixed, but the committed recovery symlink-manifest path violates “malicious journals fail closed before mutation” and “no journal deletion on invalid journal.”

Once the required remediation above is implemented and independently re-reviewed with passing evidence, Phase 1 approval can be reconsidered. No Phase 2 implementation was performed during this review.

---

## 9. Production-readiness verdict

**Production Readiness: NOT READY.**

This is assessed separately from Phase 1 approval. The scoped fail-closed blocker above remains open, Phase 2 and later audit findings remain out of scope/unresolved, and no cross-platform or production-runtime claim was verified. This re-review makes no production-readiness claim.

---

*End of report.*
