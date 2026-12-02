# 2026-11-27 Remediation Log — Phase 1 (AEF-001–AEF-005)

## Scope and status

- **Approved work:** Phase 1 only, covering the five High/Blocker findings AEF-001 through AEF-005 from `docs/archive/2026-11-27-independent-engineering-audit.md`.
- **Completed:** all five findings have fixes and regression coverage.
- **Not started:** Phase 2 and every finding outside AEF-001–AEF-005. No AEF-006+ remediation is claimed.
- **Release status:** not production-ready. The approved audit's remaining findings and the release-criteria checks (notably non-Linux verification and docs regeneration) are still open.

## AEF-001 — Interactive skill disable state is not persisted

- **Root cause:** `ai_write_skills_doc` hardcoded `Enabled: true`; the funnel, installer, and sticky-update path passed only skill IDs, so no `enabled=false` value could reach `.agentic/SKILLS.md` or `.agentic/manifest.json`. The funnel's completion text incorrectly told users to run `--update` to persist the choice.
- **Files changed:** `lib/skills.sh`, `lib/manifest.sh`, `lib/installer.sh`, `bin/agentic-init`, `tests/skills/skills-funnel.sh`, `docs/CLI.md`, `docs/INSTALL.md`.
- **Fix implemented:**
  - Added a single internal `id|true|false` record representation with `ai_skill_record_id`, `ai_skill_record_enabled`, `ai_skill_csv_records`, and `ai_skill_csv_ids`.
  - `ai_write_skills_doc` now emits each skill's recorded state instead of a hardcoded `true`.
  - `ai_activate_skills_funnel` writes the advisory document and immediately atomically updates an existing installed manifest via `ai_manifest_update_skill_states`; missing manifests are explicitly reported as advisory-only.
  - `ai_manifest_add_skill` accepts `id|enabled`; `ai_manifest_stage` emits the state for each skill; `ai_apply_plan` records states from the selected skill CSV.
  - Sticky `--update` now carries full `id|enabled` records from the installed manifest instead of `cut -d'|' -f1`.
  - Documentation now states that funnel choices are written to both files immediately and preserved by `--update`.
- **Tests added:** `tests/skills/skills-funnel.sh` gained a PTY-based test using `script(1)`: install two skills, choose `[D]isable` for the first and `[S]kip` for the second, assert `→ disabled`, `"enabled":false` for the first skill, `"enabled":true` for the skipped skill, `Enabled: false` in `SKILLS.md`, and preservation after `--update`.
- **Verification result:** `tests/skills/skills-funnel.sh` — 47 passed, 0 failed. Full suite remained green.
- **Remaining limitation:** The manifest state updater deliberately rewrites only canonical schema-1 skill lines that match a known skill ID. A manually reformatted but still valid manifest keeps its custom formatting outside those lines.

## AEF-002 — Claude adapter used prose instead of a native AGENTS.md import

- **Root cause:** `adapters/claude-code/CLAUDE.md` told Claude to read `AGENTS.md` in prose. Claude Code documentation says that when both files exist, prose is conditional; a native `@AGENTS.md` import is required for deterministic inclusion.
- **Files changed:** `adapters/claude-code/CLAUDE.md`, `framework/scripts/validate-docs.sh`, `tests/adapters/p6-adapters.sh`.
- **Fix implemented:** Put `@AGENTS.md` at the top of the adapter and kept the rest as Claude-specific wiring. The installed validator now requires `@AGENTS.md` in `CLAUDE.md` instead of merely checking for the string `AGENTS.md`.
- **Tests added:** `tests/adapters/p6-adapters.sh` asserts both the native import and the absence of the old prose-only phrase.
- **Verification result:** `tests/adapters/p6-adapters.sh` — 42 passed, 0 failed; copied validator passes on full and enterprise installs in `tests/profiles/p5-profiles.sh`.
- **Remaining limitation:** The import syntax is verified against the documented Claude Code behavior and by repository validation; no live Claude Code runtime was exercised in this environment.

## AEF-003 — SIGKILL during install left an undetectable partial state

- **Root cause:** The installer had no durable pre-mutation transaction record and wrote the installed manifest only at the end. A SIGKILL during the 95th file copy left framework files but no manifest or backup evidence, so `--status` reported `not installed`.
- **Files changed:** new `lib/journal.sh`; modified `lib/installer.sh`, `lib/manifest.sh`, `bin/agentic-init`, `lib/validator.sh`, `tests/installer/p3-rollback.sh`, `tests/installer/p3-structure.sh`, `tests/installer/p2-libraries.sh`, `tests/adapters/p6-adapters.sh`, `tests/updater/p7-remove.sh`, `tests/profiles/p5-profiles.sh`, `docs/CLI.md`, `docs/INSTALL.md`, `framework/docs/CLI_REFERENCE.md`; new `tests/installer/p3-interrupted-install.sh`.
- **Fix implemented:**
  - Added a persistent `.agentic/TRANSACTION` journal written atomically before the first target mutation. It records backup paths, planned creates/replaces with expected hashes, state-file backups, hook sources, commit hash, and whether framework state existed previously.
  - Manifest generation is now split into `ai_manifest_stage` and `ai_manifest_commit`. The staged manifest's digest is recorded in the journal before a single same-filesystem `mv` commits it.
  - Added `--recover`. It rolls back matching created/replaced files from backups, preserves files whose hashes no longer match the plan (with a warning), restores or removes generated state files, removes hooks created by the interrupted apply, removes state directories created by the apply, and clears the journal.
  - A journal whose recorded `commit_hash` matches the installed manifest is classified as committed: recovery clears the journal and keeps the installation. A committed journal with a mismatched digest is a hard validation error, never an automatic rollback.
  - `--status` reports `interrupted transaction detected`; install/update/remove refuse to proceed while a transaction is pending. An unpublished journal temporary file is safely cleared by recovery because no apply write could have started.
  - No signal traps are used or relied on; SIGKILL is handled through persistent state and digest-based classification.
- **Tests added:** new `tests/installer/p3-interrupted-install.sh` with 30 assertions:
  - SIGKILL on the 5th post-journal file copy leaves a journal and partial files; `--status` detects it; install refuses with exit 6 and names `--recover`; recovery removes all partial files and state; a normal install then succeeds.
  - A file modified after interruption is preserved with an explicit warning instead of being deleted.
  - SIGKILL after atomic manifest commit but before journal cleanup keeps the manifest and files; recovery recognizes the digest as commit proof and clears the journal.
  - An unpublished journal temp file is cleared safely.
- **Verification result:** `tests/installer/p3-interrupted-install.sh` — 30 passed, 0 failed. `tests/installer/p3-rollback.sh` — 34 passed, 0 failed after adding journal sourcing.
- **Remaining limitation:** Recovery uses recorded SHA-256 hashes rather than a full JSON semantic re-validation of every manifest field. A committed journal with a digest mismatch requires manual inspection. No macOS, Windows, WSL, or Bash 3.2 compatibility is claimed or verified.

## AEF-004 — Detection lacked requested framework/datastore identities

- **Root cause:** `config/detection.json` contained only broad ecosystem rules. Next.js, React, Django, DRF, FastAPI, Express, PostgreSQL, and Redis evidence was either folded into `node`/`python` or not represented at all.
- **Files changed:** `config/detection.json`, `tests/detector/p4-detect.sh`, `docs/CLI.md`, `framework/docs/CLI_REFERENCE.md`.
- **Fix implemented:** Added eight explicit weighted rules with stable IDs `nextjs`, `react`, `django`, `drf`, `fastapi`, `express`, `postgres`, and `redis`. Existing ecosystem rules were retained for backward compatibility.
- **Tests added:** `tests/detector/p4-detect.sh` now builds one fixture per requested stack and asserts exact output lines: high confidence for the six frameworks and medium confidence for PostgreSQL and Redis.
- **Verification result:** `tests/detector/p4-detect.sh` — 62 passed, 0 failed. Registry now exposes 18 rule IDs.
- **Remaining limitation:** Detection remains evidence-only by design; it never selects a profile or installs dependencies.

## AEF-005 — Skill `name` frontmatter violated the Agent Skills specification

- **Root cause:** All nine skills used Title Case names containing spaces. `framework/scripts/validate-docs.sh` only checked that a `name:` line existed, so the failure pattern never fired.
- **Files changed:** all nine `framework/skills/*/SKILL.md` files, `framework/scripts/validate-docs.sh`, `tests/structure/p1-structure.sh`, `tests/profiles/p5-profiles.sh`.
- **Fix implemented:** Normalized every `name:` value to lowercase kebab-case matching its directory ID. The installed validator now extracts the value and rejects missing names, non-`^[a-z0-9]+(-[a-z0-9]+)*$` values, names over 64 characters, and names that do not match the directory.
- **Tests added:** `tests/structure/p1-structure.sh` asserts all source names are lowercase kebab-case and match directory IDs; `tests/profiles/p5-profiles.sh` installs a core fixture, rewrites one installed name to `Backend API`, and asserts the copied validator fails with the kebab-case error.
- **Verification result:** `tests/structure/p1-structure.sh` — 12 passed, 0 failed; `tests/profiles/p5-profiles.sh` — 69 passed, 0 failed. All nine source values verified as lowercase kebab-case.
- **Remaining limitation:** Validation is performed in the repository and copied validator only; no external Agent Skills runtime was available for a live load test.

## Verification evidence

### Targeted suites

| Suite | Result |
| --- | --- |
| `tests/structure/p1-structure.sh` | 12 passed, 0 failed |
| `tests/installer/p2-structure.sh` | 4 passed, 0 failed |
| `tests/installer/p2-libraries.sh` | 53 passed, 0 failed |
| `tests/installer/p3-rollback.sh` | 34 passed, 0 failed |
| `tests/installer/p3-interrupted-install.sh` | 30 passed, 0 failed |
| `tests/detector/p4-detect.sh` | 62 passed, 0 failed |
| `tests/adapters/p6-adapters.sh` | 42 passed, 0 failed |
| `tests/profiles/p5-profiles.sh` | 69 passed, 0 failed |
| `tests/updater/p7-update.sh` | 47 passed, 0 failed |
| `tests/updater/p7-remove.sh` | 52 passed, 0 failed |
| `tests/skills/skills-funnel.sh` | 47 passed, 0 failed |

### Full and minimal-environment runs

- `bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**, summed suite `Passed:` totals **762**. Log: `/tmp/opencode/phase1-full-suite-final.log`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**. Log: `/tmp/opencode/phase1-minimal-env-suite-final.log`.
- `bash bin/agentic-init --check` → `framework integrity PASS` and all registry/profile manifests `PASS`.
- `git diff --check` → clean; no whitespace errors.

### Config and docs consistency checks

- Detection registry IDs: `django dotnet drf express fastapi go infra jvm nextjs node php postgres python react redis ruby rust scripts` (18 IDs).
- Skill frontmatter values: `backend-api`, `code-review`, `database-migration`, `debugging`, `feature-development`, `frontend-development`, `project-audit`, `release-check`, `security-audit` — all lowercase kebab-case and directory-matched.
- `--recover` is documented in `docs/CLI.md`, `docs/INSTALL.md`, `framework/docs/CLI_REFERENCE.md`, and CLI usage/help.
- No audit-specific `ai_manifest_add_skill "$id" "true"` call remains; remaining `enabled="true"` occurrences are explicit defaults in helper functions, not hardcoded funnel or manifest output.
- New `tests/installer/p3-interrupted-install.sh` is registered in `tests/run-tests.sh`; suite count in the public docs remains an AEF-013 item and was intentionally not changed in Phase 1.

### Repository state

- Phase 1 changed 31 tracked files and added 3 untracked files: `lib/journal.sh`, `tests/installer/p3-interrupted-install.sh`, and this log. The pre-existing untracked audit report at `docs/archive/2026-11-27-independent-engineering-audit.md` was preserved.
- `git status --short` and `git diff --stat` were reviewed after verification; no user-created files were deleted or overwritten.

## Follow-up hardening — recovery journal safety

- **Trigger:** explicit warning that `--recover` was not safe against an untrusted project `.agentic/TRANSACTION` until three issues were fixed.
- **Status:** all three issues fixed and covered by regression tests. Recovery is now fail-closed; an unfamiliar journal should still be inspected manually before recovery.
- **Files changed:** `lib/installer.sh`, `lib/skills.sh`, `lib/integrations.sh`, `docs/CLI.md`, `docs/INSTALL.md`, `framework/docs/CLI_REFERENCE.md`, `tests/installer/p3-interrupted-install.sh`, and this log.

### 1. All journal path traversal closed

- **Root cause:** recovery validated only `PLAN.dst`. `PLAN.backup_rel`, `STATE.backup_rel`, `backup_dir`, and `HOOKSOURCE.name` were used to delete, copy, or `rm -rf` paths without containment checks. A crafted journal could escape the target, and unsafe records were skipped mid-recovery rather than rejecting the whole journal.
- **Fix implemented:** added `ai_journal_validate`, `ai_journal_path_contained`, `ai_journal_backup_path_valid`, and `ai_canonical_entry_path`. Recovery now validates the entire journal before its first mutation: fields must have expected shapes, booleans must be `0|1`, hashes must be 64-character SHA-256 digests, `backup_dir` must be a single component under `.agentic/backups`, hook names must be plain basenames, and every path must be relative, free of `..`, free of symlink components, and canonical-contained under the target (backups under the journal's backup directory). Validation failure exits `6`, leaves the journal in place, and performs no partial rollback.
- **Tests added:** six malicious-journal fixtures in `tests/installer/p3-interrupted-install.sh`: traversing `CREATE` path, external `REPLACE` backup path, traversing `backup_dir`, symlinked backup path, traversing hook name, and external `STATE` backup path. Each asserts exit `6`, the rejected field in the error, the preserved journal, and an intact outside file.

### 2. User-modified state files preserved

- **Root cause:** `STATE` records stored only a backup path and a `created` flag. Recovery blindly copied the backup over `.agentic/SKILLS.md` or `.agentic/INTEGRATIONS.md`, and deleted a state file created by the interrupted apply even if the user had edited it afterward.
- **Fix implemented:** journal construction now stages the exact generated state documents before publishing the journal and records their SHA-256 digests in `STATE` records. The installer writes those same staged bytes. Recovery compares the current hash with the recorded post-write hash and the backup hash: matching files are rolled back; changed files are preserved with a warning. Legacy state records without a recorded hash are treated conservatively and are not deleted or overwritten when their provenance cannot be proven.
- **Tests added:** two SIGKILL fixtures: (a) pre-existing `SKILLS.md` modified after an interrupted skill-selection change, asserting the edit and generated content survive and the pre-existing manifest remains; (b) created `SKILLS.md` modified after interruption, asserting it is not deleted.

### 3. ORPHAN_STRIP rollback hash fixed

- **Root cause:** `ai_journal_build_lines` wrote `-` as the expected hash for `ORPHAN_REMOVE` and `ORPHAN_STRIP`. Recovery therefore treated every post-kill file as matching and overwrote it from backup, destroying edits made after the interruption.
- **Fix implemented:** `ORPHAN_STRIP` now records the SHA-256 of the staged stripped file, and `ORPHAN_REMOVE` records the pre-removal hash. Recovery compares the current file against the recorded hash and the backup hash. A matching or untouched file is restored from backup; a file with a third hash is preserved with an explicit `preserving user-modified file after interrupted orphan strip` warning.
- **Tests added:** two interrupted full-to-minimal update fixtures: an unmodified orphan strip that must restore the managed block and user content, and a modified orphan strip whose post-interruption edit must survive without the managed block being restored. The suite also asserts the journal contains a 64-character `ORPHAN_STRIP` hash.

### Verification evidence

- `tests/installer/p3-interrupted-install.sh` — **86 passed, 0 failed** (30 original assertions plus 56 new safety assertions).
- `bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**, summed suite `Passed:` totals **818**. Log: `/tmp/opencode/phase1-hardening-full-suite.log`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**. Log: `/tmp/opencode/phase1-hardening-minimal-env-suite.log`.
- `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → clean.
- `bash bin/agentic-init --check` → framework integrity `PASS`; all registries/profiles `PASS`.
- Copied `scripts/validate-docs.sh` in a temporary full install → **10 passed, 0 warnings, 0 failures** (manifest-driven docs/config validation).
- `git diff --check` → clean. `git status --short` and `git diff --stat` reviewed; no user-created files deleted or overwritten.

### Remaining limitations

- Legacy journals lacking state or orphan hashes are handled conservatively: state/orphan content is preserved when provenance cannot be proven rather than risking data loss.
- Fail-closed validation may block recovery if a user introduces a symlink into a recorded path after an interruption; such cases require manual inspection.
- A committed journal with a manifest digest mismatch still requires manual intervention.
- No macOS, Windows, WSL, or Bash 3.2 compatibility is claimed or verified.

## Follow-up hardening — backup and manifest preservation (AEF-P1-R4/R5)

- **Status:** R4 and R5 fixed and covered by regression tests. Phase 2 was not started and no unrelated module was changed.
- **Files changed:** `lib/installer.sh`, `tests/installer/p3-interrupted-install.sh`, and this log.

### AEF-P1-R4 — Preserve original backups

- **Root cause:** recovery removed a backup when it preserved a user-modified target, removed backups even when `cp` failed, and could recursively remove the backup directory despite unresolved records.
- **Fix implemented:** added `ai_recovery_restore_backup`, which copies to a same-directory temporary file, verifies the copy hash, moves it into place, and verifies the destination hash. The original backup is deleted only after that helper succeeds. User-modified targets are preserved with their backups untouched. Any failed or unverifiable restore preserves the backup, preserves the transaction journal, sets a nonzero exit, and reports `recovery incomplete`. The backup directory is never recursively removed while recovery is incomplete or any backup file remains.
- **Idempotence:** an incomplete recovery can be rerun safely. A retry restores and verifies the retained backup, deletes it only after success, clears the journal, and a third run is a no-op.
- **Tests added:** interrupted `REPLACE` fixtures for (a) user-modified target with retained original backup, (b) unmodified target with verified restore and backup deletion, (c) injected restore failure preserving backup/journal/directory, followed by successful retry and idempotent third run. Existing state and orphan-strip fixtures now also assert their original backups survive when user edits are preserved.

### AEF-P1-R5 — Manifest provenance

- **Root cause:** recovery deleted `.agentic/manifest.json` solely because `manifest_existed=0`, with no proof that the current file was generated by the interrupted transaction.
- **Fix implemented:** journals now carry a `manifest_hash` field, populated with the staged manifest digest before commit and validated as blank or a 64-character SHA-256 digest. Recovery deletes a generated manifest only when that digest is recorded and the current manifest still matches. Missing provenance, hash mismatch, or a symlinked manifest is preserved with a warning, keeps the journal, exits nonzero, and requires manual resolution.
- **Tests added:** real interrupted-install fixture with an unexpected manifest created after interruption; synthetic journal with a recorded manifest hash and a user-modified manifest; synthetic journal with a matching manifest hash proving the verified file is removable.

### Verification evidence

- Focused suites:
  - `bash tests/installer/p3-interrupted-install.sh` → **136 passed, 0 failed**. Log: `/tmp/opencode/r4r5-p3-interrupted-install.sh.log`.
  - `bash tests/installer/p3-rollback.sh` → **34 passed, 0 failed**. Log: `/tmp/opencode/r4r5-p3-rollback.sh.log`.
  - `bash tests/updater/p7-update.sh` → **47 passed, 0 failed**. Log: `/tmp/opencode/r4r5-p7-update.sh.log`.
  - `bash tests/installer/p2-libraries.sh` → **53 passed, 0 failed**. Log: `/tmp/opencode/r4r5-p2-libraries.sh.log`.
- `bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**, summed suite `Passed:` totals **868**. Log: `/tmp/opencode/r4r5-full-suite.log`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**. Log: `/tmp/opencode/r4r5-minimal-env-suite.log`.
- `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → clean.
- `bash bin/agentic-init --check` → framework integrity `PASS`; all registries/profiles `PASS`.
- Copied `scripts/validate-docs.sh` in a temporary full install → **10 passed, 0 warnings, 0 failures**.
- `git diff --check` → clean. `git status --short` reviewed; the untracked audit report and earlier remediation files remain present.

### Remaining limitations

- An incomplete recovery intentionally keeps the journal and backups; it must be rerun or resolved manually before a fresh install is attempted.
- An unexpected or user-modified manifest requires manual resolution; recovery will not guess its provenance.
- Legacy journals without `manifest_hash` cannot prove manifest provenance and are handled conservatively.
- No macOS, Windows, WSL, or Bash 3.2 compatibility is claimed or verified.

## Follow-up hardening — missing backup integrity (AEF-P1-R6)

- **Status:** R6 fixed and covered by regression tests. Phase 2 was not started and no unrelated module was changed.
- **Files changed:** `lib/installer.sh`, `tests/installer/p3-interrupted-install.sh`, and this log.

### AEF-P1-R6 — Missing backup must never be silently accepted

- **Root cause:** the recovery loop used `continue` when a `PLAN` backup was missing. `STATE` recovery also treated a missing referenced backup as an empty-hash case. A required backup could therefore disappear without recovery reporting an error or preserving the journal as unresolved.
- **Fix implemented:** both `PLAN` (`REPLACE`, `ORPHAN_REMOVE`, `ORPHAN_STRIP`) and `STATE` records now mark recovery incomplete, return nonzero, preserve the transaction journal, preserve all remaining backups, and report `recovery incomplete` when a referenced backup is missing. No successful rollback is reported for that case. A retry remains safe: it re-evaluates the same journal, makes no destructive change while the backup is still absent, and can complete after the backup is supplied.
- **Unprocessed-record handling:** a journal contains the full pre-mutation plan, so a record that was never reached can legitimately have no backup. New journals now record the original backup SHA-256 digest in the final record field; recovery treats a missing backup as unprocessed only when the destination still matches that recorded digest. Legacy `ORPHAN_REMOVE` journals fall back to their original hash. Any other legacy missing-backup case is left for manual resolution.
- **Additional integrity improvement:** the recorded original digest is validated against the actual backup hash before restoration for both `PLAN` and `STATE` records. A mismatch is incomplete recovery, preserves the backup and journal, and never restores unverified bytes.
- **Compatibility:** journal validation accepts legacy `PLAN` and `STATE` records without the optional final digest field and new records that include it; `-` or an absent digest remains valid when no backup is required. Existing recovery guarantees from the earlier hardening remain in place.
- **Tests added:** missing-backup cases for `REPLACE`, `ORPHAN_REMOVE`, `ORPHAN_STRIP`, and `STATE`, each asserting nonzero exit, `recovery incomplete`, no successful-rollback claim, retained journal, and retained remaining backups; repeated-recovery safety for each case; repair-and-retry after supplying the `REPLACE` backup; tampered backup digest detection; and assertions that real interrupted journals record the original backup digest.

### Verification evidence

- Focused suites:
  - `bash tests/installer/p3-interrupted-install.sh` → **207 passed, 0 failed**. Logs: `/tmp/opencode/r6-focused.log`, `/tmp/opencode/r6-p3-interrupted-install.sh.log`.
  - `bash tests/installer/p3-rollback.sh` → **34 passed, 0 failed**. Log: `/tmp/opencode/r6-p3-rollback.sh.log`.
  - `bash tests/updater/p7-update.sh` → **47 passed, 0 failed**. Log: `/tmp/opencode/r6-p7-update.sh.log`.
  - `bash tests/installer/p2-libraries.sh` → **53 passed, 0 failed**. Log: `/tmp/opencode/r6-p2-libraries.sh.log`.
- `bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**, summed suite `Passed:` totals **939**. Log: `/tmp/opencode/r6-full-suite.log`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**. Log: `/tmp/opencode/r6-minimal-env-suite.log`.
- `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → clean.
- `bash bin/agentic-init --check` → framework integrity `PASS`; all registries/profiles `PASS`.
- Copied `scripts/validate-docs.sh` in a temporary full install → **10 passed, 0 warnings, 0 failures**.
- `git diff --check` → clean. `git status --short` reviewed; the untracked audit report and earlier remediation files remain present.

### Remaining limitations

- A missing or tampered backup intentionally keeps the journal unresolved; manual restoration of the missing backup, or manual resolution, is required before recovery can complete.
- Legacy journals without an original backup digest cannot prove that a missing backup belonged to an unprocessed record and are handled conservatively.
- No macOS, Windows, WSL, or Bash 3.2 compatibility is claimed or verified.
- The audit verdict remains `NOT READY`; no production-readiness claim is made.

## Follow-up hardening — safe recovery temporary files (AEF-P1-R7)

- **Status:** R7 fixed and covered by regression tests. Phase 2 was not started and no unrelated module was changed.
- **Files changed:** `lib/installer.sh`, `tests/installer/p3-interrupted-install.sh`, and this log.

### AEF-P1-R7 — Never remove a pre-existing recovery path

- **Root cause:** `ai_recovery_restore_backup` used `.agentic-recovery.$$`, removed that predictable path before copying, and could therefore delete a pre-existing user file with the same name.
- **Fix implemented:** the helper now creates a unique file with `mktemp "$dest_dir/.agentic-recovery.XXXXXX"` inside the destination directory. Same-directory placement preserves atomic `mv` behavior. No pre-existing path is removed; cleanup is limited to the exact file created by the current call. On copy failure, hash mismatch, or move failure that file is removed and the original backup is preserved. After a successful move the tracked path is cleared so cleanup cannot delete a later replacement file. Destination hash verification and retry safety are unchanged.
- **Tests added:** a direct restoration test occupies the old predictable `.agentic-recovery.$$` name with a user file, records the generated mktemp path, restores the destination from a real interrupted `REPLACE` backup, and asserts that the pre-existing file is unchanged, the destination has the correct original bytes, the backup remains, the generated temporary file is gone, and no other recovery temporary files are leaked.

### Verification evidence

- `bash tests/installer/p3-interrupted-install.sh` → **218 passed, 0 failed**. Logs: `/tmp/opencode/r7-focused.log`, `/tmp/opencode/r7-p3-interrupted-install.sh.log`.
- `bash tests/installer/p3-rollback.sh` → **34 passed, 0 failed**. Log: `/tmp/opencode/r7-p3-rollback.sh.log`.
- `bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**, summed suite `Passed:` totals **950**. Log: `/tmp/opencode/r7-full-suite.log`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit `0`, **24 suites run, 0 suites failed**. Log: `/tmp/opencode/r7-minimal-env-suite.log`.
- `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → clean.
- `bash bin/agentic-init --check` → framework integrity `PASS`; all registries/profiles `PASS`.
- Copied `scripts/validate-docs.sh` in a temporary full install → **10 passed, 0 warnings, 0 failures**.
- `git diff --check` → clean. `git status --short` reviewed; the untracked audit report and earlier remediation files remain present.

### Remaining limitations

- `mktemp` is required in the recovery environment; the minimal-environment suite includes `/usr/bin` and passes.
- No macOS, Windows, WSL, or Bash 3.2 compatibility is claimed or verified.
- The audit verdict remains `NOT READY`; no production-readiness claim is made.

## Handoff to Phase 2

Phase 1 and its recovery-journal hardening are complete and verified. Phase 2 has not started. The next phase should address the remaining critical workflow/test reliability gaps from the audit (AEF-006 onward as scoped by the user), followed by the later phased findings. Do not claim production readiness until those phases pass and all documentation matches behavior.

## Remediation — REV-JOURNAL-FAILCLOSED

- **Status:** fixed in this remediation; the later independent re-review identified the follow-up `REV-SYMLINKED-MANIFEST-RECOVERY` documented below. The independent review reports were not modified to claim approval.
- **Blocker:** `REV-JOURNAL-FAILCLOSED`.
- **Root cause:** `ai_transaction_pending()` returned not-pending immediately for `status|committed` before `ai_journal_validate()` ran. Callers checked only `ai_transaction_pending`, so `install`, `--update`, and `--remove` could mutate with a malformed committed journal. `--recover` was already fail-closed.
- **Minimal fix:**
  - `lib/journal.sh`, `ai_transaction_pending`: if a journal exists, call `ai_journal_validate "$target"` first; return `AI_EXIT_VALIDATION` on invalid. `status=committed` is not a shortcut. A committed transaction is not pending only with non-empty `commit_hash` + non-symlinked `.agentic/manifest.json` + current SHA-256 matching `commit_hash`. `status=committed` without matching commit proof is invalid.
  - `ai_transaction_state`: propagate `AI_EXIT_VALIDATION`; `bin/agentic-init --status` exits 6 on invalid journal.
  - `bin/agentic-init`, `install|update` and `remove`: capture `transaction_rc`; `AI_EXIT_VALIDATION` exits 6 before any mutation; pending valid journal still exits 6 naming `--recover`.
  - `lib/installer.sh`, `ai_journal_validate`: require non-empty transaction `id` in addition to schema, status, hashes, containment, symlink checks, etc. (No `id` semantics changed; IDs are not used as paths.)
  - `lib/installer.sh`, `ai_transaction_recover` no-journal branch: propagate validation; no new recovery rewrite.
- **Not changed:** `ai_recovery_restore_backup`, backup rules, manifest provenance checks, `ORPHAN_*` hashes, `STATE`, `HOOKSOURCE`, `ai_manifest_stage/commit`, retry/idempotence. Existing valid committed detection preserved.
- **Regression tests:** new `tests/installer/p3-journal-failclosed.sh`, registered in `tests/run-tests.sh`.
  - Invalid schema + committed; invalid transaction ID + committed; missing required field + committed; invalid backup path + committed; invalid manifest provenance + committed.
  - Across `install`, `--update`, `--remove`, `--recover`: exit 6; zero mutation (full recursive file + SHA-256 snapshot unchanged); journal preserved; manifest preserved; user file preserved.
  - Valid committed: `--status` no mutation; `--recover` clears only journal; manifest + user file retained; `commit_hash`/`manifest_hash` matching current.
  - Valid pending: `applying` reports interrupted; `install` refuses before mutation; journal retained.
  - Result: `Passed: 110`, `Failed: 0`.
- **Focused reproduction after fix (temp targets):** invalid `schema|999` + `status|committed`: `--recover` rc=6 no mutation; `install` rc=6 no mutation; `--remove` rc=6 no mutation; `--status` rc=6. On installed target, `--remove` rc=6 with manifest/journal/AGENTS.md retained.
- **Verification evidence:**
  - `bash tests/installer/p3-journal-failclosed.sh` → exit 0; `Passed: 110`, `Failed: 0`.
  - `bash tests/run-tests.sh` → exit 0; `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1060`, `Failed: 0`.
  - `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit 0; `Suites run: 25`, `Suites failed: 0`.
  - `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → clean.
  - `bash bin/agentic-init --check` → `framework integrity PASS`; manifests PASS.
  - `git diff --check` → clean.
- **Remaining limitations:** independent re-review still required; no approval claimed. `ai_transaction_pending` still relies on `ai_journal_validate`, which validates journal shape/paths/digests, not full semantic manifest JSON beyond digest matching. `ai_transaction_recover` committed path retains original `commit_hash` semantics. No macOS/WSL/Windows/Bash 3.2 verification. Production readiness `NOT READY`.

---

## Remediation — REV-SYMLINKED-MANIFEST-RECOVERY

- **Status:** fixed in this remediation; a fresh independent re-review is still required. No Phase 1 approval or production-readiness claim is made.
- **Source report:** `docs/reviews/2026-11-29-phase1-final-rereview.md`. That report and `docs/reviews/2026-11-28-phase1-final-approval-review.md` were left immutable.

### Root cause verified in source

- `lib/journal.sh:28` requires `-f "$manifest" && ! -L "$manifest"` before `ai_transaction_pending` treats a committed journal as not-pending. This is why `install`, `--update`, `--remove`, and `--status` already rejected a symlinked manifest.
- Before this fix, `lib/installer.sh:1209` (pre-fix numbering) tested only `-n "$commit_hash" && -f "$manifest"` in the `ai_transaction_recover` committed fast path. Bash `-f` follows symlinks, and `ai_hash_file` (`lib/common.sh:20-30`) also hashes through the symlink. When the symlink target matched `commit_hash`, recovery treated the transaction as atomically committed.
- The journal was deleted at `lib/installer.sh:1212` by `ai_journal_remove "$target"`. That helper (`lib/journal.sh:122-127`) removes `.agentic/TRANSACTION` and matching `.TRANSACTION.tmp.*` files. No manifest, backup, or user-file deletion occurred in the observed reproduction; the wrongly consumed object was the journal.
- No destructive recovery cleanup occurred before symlink validation on the final-journal path. `ai_journal_validate` was called first at `lib/installer.sh:1203` and is read-only. The temp-journal cleanup at `1188-1195` belongs only to the no-final-journal branch and was not involved.
- `ai_journal_validate` did not previously check the type or symlink state of `.agentic/manifest.json`, so a matching hash could launder an unsafe manifest only in the recovery committed path.

### Fix applied

- `lib/installer.sh`, `ai_journal_validate`: added an early manifest type/symlink check immediately after the journal and `.agentic` checks, before schema/record validation and before any caller can mutate state.
  - A symlinked `.agentic/manifest.json` returns `AI_EXIT_VALIDATION` (exit 6 from the CLI).
  - A present manifest that is not a regular file also returns `AI_EXIT_VALIDATION`.
  - A missing manifest is not rejected by this shape check; existing manifest-existed/provenance rules still apply.
- `lib/installer.sh`, `ai_transaction_recover`: the committed fast path now requires `-f "$manifest" && ! -L "$manifest"` in addition to a non-empty `commit_hash` and exact SHA-256 match. It mirrors `ai_transaction_pending` and prevents a matching symlink-target digest from being sufficient proof.
- `tests/installer/p3-journal-failclosed.sh`: snapshots now include symlinks and their link targets; all relevant paths include `--status`; new cases cover committed matching symlink, committed mismatching symlink, pending symlink, valid regular committed, valid regular pending, symlink-target preservation, journal/backup preservation, repeated rejected recovery, and repeated successful pending recovery.
- No CLI dispatch, pending-journal contract, backup rule, mktemp rule, or Phase 2 code was changed.

### Data-preservation evidence

For committed matching symlink, committed mismatching symlink, and pending symlink cases across `install`, `--update`, `--remove`, `--recover`, and `--status`:

- exit code is `6`;
- recursive file/symlink snapshot is unchanged;
- `.agentic/TRANSACTION` is preserved;
- `.agentic/manifest.json` remains the same symlink and is not replaced or deleted;
- `.agentic/real-manifest` bytes are unchanged;
- `.agentic/backups/B1/keep.txt` is preserved;
- `user-file.txt` remains unchanged;
- two consecutive `--recover` attempts produce the same exit and the same snapshot.

Regular committed journals still proceed for `install`, `--update`, `--remove`, `--recover`, and `--status`. Regular pending journals still report interrupted on `--status`, refuse `install`/`--update`/`--remove` with exit 6, and recover successfully and idempotently.

### Verification evidence

- `bash tests/installer/p3-journal-failclosed.sh` → exit 0; `Passed: 316`, `Failed: 0`.
- `bash tests/run-tests.sh` → exit 0; `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1266`, `Failed: 0`.
- `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → exit 0; `Suites run: 25`, `Suites failed: 0`; summed `Passed: 1266`, `Failed: 0`.
- `bash /tmp/opencode/independent-rev-journal-failclosed.sh` → exit 0; `Passed: 323`, `Failed: 0` (the three previous symlink-recovery failures are now passing).
- `bash /tmp/opencode/independent-symlink-fix-probe.sh` → exit 0; `Passed: 151`, `Failed: 0`. This out-of-tree probe independently covered matching/mismatching/pending symlinks, all five CLI paths, target-byte preservation, and repeated recovery.
- `bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh` → exit 0; no output.
- `bash bin/agentic-init --check` → exit 0; `framework integrity PASS (agentic-init 0.1.0)`; manifests PASS.
- Installed validator positive: full install to a temp target followed by `bash "$T/scripts/validate-docs.sh"` → exit 0; `Passed: 10`, `Warnings: 0`, `Failures: 0`.
- Installed validator negative: after changing an installed skill name to `Backend_API`, `bash "$T/scripts/validate-docs.sh"` → exit 1; `Passed: 9`, `Warnings: 0`, `Failures: 1`; failure: `skill name must be lowercase kebab-case`.
- `git diff --check` → exit 0; no output.
- Review-report hashes remained unchanged: original `19a5001e3ca34146dfbe7183c3f15bf435001994ff62edac597d4be78ce9b19a`; re-review `c5ae6258e4f50bf4092b0ec388cff6a12a60495a476212b9ba24e549b5b7102c`.

### Remaining limitations

- A fresh independent re-review is required before any Phase 1 closure decision. This remediation entry does not claim approval.
- `ai_journal_validate` still validates journal shape, path containment, symlink components, and digest formats; it does not parse the full semantic JSON of the installed manifest beyond recorded digest checks.
- Only the current Linux/Bash environment was exercised. No macOS, Windows, WSL, BSD, or Bash 3.2 claim is made. `shellcheck` was not used.
- The committed journal used in remove-path tests is an injected stale journal fixture; normal installs remove their journal after commit. No remove-flow behavior was changed.
- Phase 2 remains untouched. Production readiness remains `NOT READY`.
