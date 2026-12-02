# AEF Phase 2 — Execution Planning

**Date:** 2026-11-29  
**Project:** `agentic-engineering-framework`  
**Mode:** PLANNING ONLY. No application/CLI/test source changes. No Phase 2 implementation started. Wait for explicit approval before implementation.  
**Production readiness:** `NOT READY`.

---

## 1. Phase 1 Gate Result

**Gate result: PASSED WITH CONDITIONS.**

Authoritative Phase 1 final re-review:

- `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md` — **`APPROVED WITH CONDITIONS`**; `REV-JOURNAL-FAILCLOSED` resolved; `REV-SYMLINKED-MANIFEST-RECOVERY` resolved; no remaining blocker in reviewed scope; production `NOT READY`.

Preserved historical records (not edited):

- `docs/reviews/2026-11-28-phase1-final-approval-review.md` — original independent review `NOT APPROVED`, preserved.
- `docs/reviews/2026-11-29-phase1-final-rereview.md` — historical `NOT APPROVED` re-review, preserved. The later `...rereview-2.md` explicitly supersedes it for post-fix review; this task treats `...final-approval-rereview-2.md` as authoritative.
- `docs/archive/2026-11-27-independent-engineering-audit.md` — original audit, not modified.
- `docs/remediation/2026-11-27-phase1-remediation.md` — Phase 1 remediation evidence, not modified by this planning task.

Inspected evidence inputs:

- `docs/archive/2026-11-27-independent-engineering-audit.md`
- `docs/remediation/2026-11-27-phase1-remediation.md`
- `docs/reviews/2026-11-28-phase1-final-approval-review.md`
- `docs/reviews/2026-11-29-phase1-final-rereview.md`
- `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md`

### Conditions carried into Phase 2

From `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md` Section 8:

1. Phase 1 changes + report must remain committed/closed cleanly; current HEAD `168d093` contains reviewed remediation + `REV-SYMLINKED-MANIFEST-RECOVERY` + reports. Do not begin Phase 2 on uncommitted half-states.
2. Prior review reports remain immutable; no historical `NOT APPROVED` report is edited to claim approval.
3. `APPROVED WITH CONDITIONS` covers Phase 1 + named journal regressions only; **not Phase 2** and **not production readiness**.
4. Production deployment not approved; `Production Readiness: NOT READY`.
5. Manifest proof remains digest/type based. `ai_journal_validate` does not semantically parse full installed manifest JSON beyond digest checks + schema checks elsewhere. This remains a documented limitation.
6. Only current Linux/Bash exercised. No macOS/Windows/WSL/BSD/Bash 3.2 claim. `shellcheck` not used. Cross-platform is Phase 2 work.
7. Live Claude Code `/context all` and external Agent Skills runtime were not available; AEF-002/AEF-005 evidence is static + suite + installed-validator. `AEF-014`, `AEF-024`, `AEF-008`, `FKI-008`, `FKI-010` remain relevant.
8. Committed-journal `remove` cases use injected stale-journal fixtures; no remove-flow production behavior changed in Phase 1. `AEF-009` remains Phase 2.

### Phase 1 completed scope (not re-planned as unresolved)

- `AEF-001` interactive skill enable/disable persistence; manifest + `SKILLS.md`; `--update` preserves disabled; invalid unknown skill safe.
- `AEF-002` native Claude `@AGENTS.md` import; note `AEF-014` hook-path contradiction remains separate.
- `AEF-003` SIGKILL-safe transaction journal + `--recover`.
- `AEF-004` requested `nextjs`, `react`, `django`, `drf`, `fastapi`, `express`, `postgres`, `redis`.
- `AEF-005` nine lowercase kebab-case skill names + validation.
- `AEF-P1-R4` original backup preservation; `AEF-P1-R5` manifest provenance; `AEF-P1-R6` missing backup; `AEF-P1-R7` safe temp.
- `REV-JOURNAL-FAILCLOSED` invalid committed journal fail-closed before mutation.
- `REV-SYMLINKED-MANIFEST-RECOVERY` symlinked/non-regular manifest rejected before recovery mutation.
- Phase 1 retained backup/provenance/orphan/temp rules; no Phase 2 item below may weaken them.

---

## 2. Remaining Finding Counts

Original audit `docs/archive/2026-11-27-independent-engineering-audit.md`: **0 Critical, 5 High, 13 Medium, 6 Low = 24 total.**

After independently verified Phase 1 closure, original-audit remaining counts:

| Severity | Original | Addressed in Phase 1 | Remaining for Phase 2 / later |
|---|---:|---:|---:|
| Critical | 0 | 0 | **0** |
| High | 5 | 5 (`AEF-001`, `AEF-002`, `AEF-003`, `AEF-004`, `AEF-005`) | **0** |
| Medium | 13 | 0 in Phase 1 (no `AEF-006+` claimed) | **13** |
| Low | 6 | 0 | **6** |
| **Total** | **24** | **5** | **19** |

Phase 1 recovery findings `AEF-P1-R4`–`AEF-P1-R7`, `REV-JOURNAL-FAILCLOSED`, `REV-SYMLINKED-MANIFEST-RECOVERY` are **resolved**, not counted in remaining original-audit severity totals. Phase 1 non-blocking limitations remain listed in `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md` and Section 6 below; they do not change original severity IDs.

---

## 3. Phase 1 Cross-Reference (All Original Findings)

| ID | Sev | Original finding | Phase 1 status | Phase 2 disposition |
|---|---|---|---|---|
| `AEF-001` | High | Skill enable/disable not persisted | Fixed + tested | Not unresolved; preserve; `AEF-006`, `AEF-007`, `AEF-009`, `AEF-015`, `AEF-018`, `AEF-024` remain separate |
| `AEF-002` | High | Claude adapter lacked native `@AGENTS.md` | Fixed statically + validator | Live Claude runtime still not verified; `AEF-014` remains |
| `AEF-003` | High | SIGKILL left undetectable partial install | Fixed journal + `--recover` | No Phase 1 blocker; production cross-platform not ready; `AEF-008` plan/apply symlink still separate |
| `AEF-004` | High | Missing requested framework/datastore rules | Fixed `nextjs`,`react`,`django`,`drf`,`fastapi`,`express`,`postgres`,`redis` | `AEF-010`, `AEF-011`, `AEF-012`, `AEF-020`, `AEF-021`, `AEF-013` remain; detection still evidence-only |
| `AEF-005` | High | Skill names not spec-compliant | Fixed all 9 + validation | Live external Agent Skills runtime not tested; `AEF-016` tests, `AEF-024` wording remain |
| `AEF-P1-R4` | P1 | Original backup preservation | Fixed `ai_recovery_restore_backup` verified restore | Not remaining; `AEF-P1-R5/R6` separate; `ai_rollback` non-blocking hardening in Section 6 |
| `AEF-P1-R5` | P1 | Manifest provenance | Fixed + symlink recovery regression `REV-SYMLINKED-MANIFEST-RECOVERY` | Digest/type not full semantic JSON; `AEF-009` remove cleanup remains |
| `AEF-P1-R6` | P1 | Missing backup handling | Fixed nonzero/incomplete + retain + retry | Not remaining; legacy conservatism retained |
| `AEF-P1-R7` | P1 | Predictable temp collision | Fixed `mktemp` + cleanup + hash verify | Not remaining; `mktemp` required |
| `REV-JOURNAL-FAILCLOSED` | P1 | Invalid committed journal bypass | Fixed validate-first + callers | Not remaining |
| `REV-SYMLINKED-MANIFEST-RECOVERY` | P1 | Symlinked manifest committed proof | Fixed non-symlink + digest | Not remaining |
| `AEF-006` | Medium | `--skills` omitted from inspection guard | Not remediated Phase 1 | `P2-01` |
| `AEF-007` | Medium | `--activate-skills` bypasses `ai_validate_target` | Not remediated Phase 1 | `P2-01` |
| `AEF-008` | Medium | Dry-run vs apply symlinked-parent divergence | Not remediated Phase 1; Phase 1 didn't weaken symlink checks | `P2-02` |
| `AEF-009` | Medium | Uninstall leaves `.agentic/SKILLS.md` | Not remediated Phase 1; `SKILLS.md` generated | `P2-03` |
| `AEF-010` | Medium | Literal `file[word]` false workspace marker | Not remediated Phase 1 | `P2-04` |
| `AEF-011` | Medium | Symlinked target false `unknown` | Not remediated Phase 1 | `P2-04` |
| `AEF-012` | Medium | Installed `detect-stack.sh` divergent | Not remediated Phase 1 | `P2-05` |
| `AEF-013` | Medium | Stale/contradictory public docs | Not fully remediated; Phase 1 says AEF-013 remains; current counts changed to 25 suites but not all docs synced | `P2-06` |
| `AEF-014` | Medium | `.agent/hooks` vs `git rev-parse --git-path hooks` | Not remediated; `AEF-002` import doesn't fix hook path | `P2-05` / `P2-06` |
| `AEF-015` | Medium | `--skills` + `minimal` phantom skills | Not remediated Phase 1 | `P2-03` |
| `AEF-016` | Medium | Hardcoded suite registration + false positives | Not remediated Phase 1; new `p3-journal-failclosed` registered manually; 110→316 coverage in rereview-2 | `P2-07` |
| `AEF-017` | Medium | Cross-platform + Bash 3.2 claims unverified | Not remediated; Phase 1 says Linux only | `P2-08` |
| `AEF-018` | Medium | Integration advisories without `--with` + doc mismatch | Not remediated Phase 1 | `P2-05` |
| `AEF-019` | Low | Dry-run force message can be wrong for hard conflicts | Not remediated | `P2-01` |
| `AEF-020` | Low | Workspace confidence overstates weak evidence | Not remediated | `P2-04` |
| `AEF-021` | Low | Detection depth `AI_DETECT_MAX_DEPTH=4` undocumented | Not remediated | `P2-04` |
| `AEF-022` | Low | OpenCode README understates architect permissions | Not remediated | `P2-06` |
| `AEF-023` | Low | Inert profile `adapters` + duplicate installed bodies | Not remediated | `P2-06` |
| `AEF-024` | Low | Hygiene: short-circuit docs, activation claim, test temp fixture | Not remediated | `P2-01` / `P2-06` |

### Non-original carry-overs

- `FKI-011` — optional external tools (`graphify`, `superpowers`, `taste-skill`, `ui-ux-pro-max`) remain **declaration-only**; no auto-install/execution. `AEF-018` is the documentation/advisory-boundary issue; `graphify` skill availability does not change `FKI-011`.
- `FKI-008`, `FKI-010`, `FKI-013` — live adapter enforcement, static analysis (`shellcheck` not used), non-Linux not verified. Carried into `P2-08`.
- `AEF-024` `graphify` `AEF-002` live checks not available. Not invented as a new severity.

---

## 4. Risk Prioritization

**Ordering principle:** data-loss/corruption + malicious state > security/install recovery > silent wrong detection > generated installation correctness > cross-platform > docs/tests > low wording. Existing Phase 1 backup/provenance/fail-closed invariants must not be weakened.

1. **`P2-02` symlink plan/apply (`AEF-008`)** — highest reliability/security after Phase 1: dry-run currently says safe when real apply refuses. Small planner fix; no data loss observed in original probe, but safe-plan contract broken. 
2. **`P2-03` skill/uninstall + phantom skills (`AEF-009`,`AEF-015`)** — `SKILLS.md` leftover + manifest says skill installed when no `SKILL.md`. Touches install/remove/manifest. Must preserve backups + provenance. 
3. **`P2-01` CLI guard + preflight + `SKILLS_CSV` sticky + `--activate-skills` target + dry-run wording + hygiene (`AEF-006`,`007`,`019`,`024`)** — no broad rewrite; prevents invalid inspection combos + mutating missing targets. `AEF-006` guard also protects `--activate-skills`. 
4. **`P2-04` detection correctness (`AEF-010`,`011`,`020`,`021`,`013` parts; retains `AEF-004`)** — false positive monorepo + symlink unknown can mislead stack/profile decisions. No auto stack selection; evidence-only. 
5. **`P2-05` installed adapter truth (`AEF-012`,`014`,`018`, `FKI-011`,`AEF-002` live note)** — two stack-evidence commands disagree; hook path wrong; advisory external commands contradict `FKI-011`. 
6. **`P2-06` docs/profile truth + metadata (`AEF-013`,`014`,`022`,`023`,`024`,`AEF-005` live note)** — docs SSoT; no behavior change except `P2-05` hook path. 
7. **`P2-07` test reliability (`AEF-016`,`AEF-017` parts)** — auto-discovery + no false-positive assertions + PTY + failure paths. Needed to safely execute P2 batches; can precede other batches. 
8. **`P2-08` cross-platform (`AEF-017`,`FKI-008`,`FKI-010`,`FKI-013`)** — actual Linux-only today. Bash 3.2 + BSD/macOS + CI + `shellcheck`; no production readiness. 

**Not Phase 2:** `AEF-001..005`, `AEF-P1-R4..R7`, `REV-JOURNAL-FAILCLOSED`, `REV-SYMLINKED-MANIFEST-RECOVERY`. **Not production readiness.** No unrelated refactor.

---

## 5. Proposed Phase 2 Scope

- `P2-01` CLI safety: `AEF-006`, `AEF-007`, `AEF-019`, `AEF-024`.
- `P2-02` planner symlink correctness: `AEF-008`.
- `P2-03` skill install/remove integrity: `AEF-009`, `AEF-015`, preserves `AEF-001`,`AEF-005`.
- `P2-04` detection correctness: `AEF-010`, `AEF-011`, `AEF-020`, `AEF-021`; doc `AEF-013`; preserves `AEF-004`.
- `P2-05` installed adapter + hooks + advisory truth: `AEF-012`, `AEF-014`, `AEF-018`, `FKI-011`; `AEF-002` live runtime note; `AEF-014` docs.
- `P2-06` docs/profile metadata truth: `AEF-013`, `AEF-014`, `AEF-022`, `AEF-023`, `AEF-024`, `AEF-016` doc counts; `AEF-005` external validator note.
- `P2-07` test reliability: `AEF-016`, `AEF-017` test parts, `AEF-024` test fixture.
- `P2-08` cross-platform + toolchain: `AEF-017`, `FKI-008`, `FKI-010`, `FKI-013`; no new platform claim without evidence.
- `P2-09` optional hardening: non-blocking Phase1 `ai_rollback` verified restoration; not original `AEF-*`; consider after scoped findings, no blocker.

**Not silently dropped:** all 19 remaining original IDs appear above. `AEF-013` spans docs; `AEF-014` spans adapter + workflow + hooks; `AEF-024` spans help/list/test. 

---

## 6. Phase 1 Non-Blocking Limitations Carried Forward

- `ai_rollback` (`lib/installer.sh`) non-SIGKILL rollback uses `cp -p` + remove on `cp` success; not `ai_recovery_restore_backup` hash verification. Not a Phase 1 blocker; `P2-09`.
- Manifest proof digest/type, not full semantic JSON. `AEF-013` docs accuracy separate.
- Legacy journals conservative; no trust for destructive cleanup.
- `mktemp` required; no macOS/WSL/Windows/BSD/Bash 3.2.
- `FKI-011` declaration-only external tools. No auto-install. `AEF-018` docs/advisory.
- `AEF-014` `.agent/hooks` contradiction. `AEF-022` architect permissions. `AEF-023` profile `adapters` inert + duplicate bodies. `AEF-024` wording. `AEF-013` stale docs.
- `AEF-017` no `shellcheck`, no non-Linux. 
- Live Claude + external Agent Skills runtime not tested.

---

## 7. Implementation Batches + Task/Dependency Matrix

Each task must be separate, reversible, tested. No implementation begins without explicit approval. 

**Common safety constraints:** preserve user data + existing backups; no destructive cleanup without ownership/provenance; no broad rewrites; no unrelated modules; backward compatible unless documented decision; regression test before/alongside; docs sync; Phase 1 invariants not weakened.

### `P2-01` CLI safety (`AEF-006`,`AEF-007`,`AEF-019`,`AEF-024`)

| Field | Content |
|---|---|
| Finding ID | `AEF-006`; `AEF-007`; `AEF-019`; `AEF-024`. Severities: Medium, Medium, Low, Low. |
| Problem | `--skills` not in inspection-modifier guard; `--activate-skills` no `ai_validate_target`; `--dry-run --force` misleading hard conflict; `--help/--version` short-circuit not documented; `--list-skills` claims activation; test uses real repo. |
| Evidence / affected files | `bin/agentic-init` action parser + `install|update` guard + `activate-skills` + `--remove` + dry-run conflict; `lib/skills.sh` `ai_list_skills`, `ai_activate_skills_funnel`, `ai_write_skills_doc`; `tests/installer/p2-cli.sh`, `tests/skills/skills-funnel.sh`, `tests/profiles/p5-profiles.sh`; `docs/CLI.md`, `framework/docs/CLI_REFERENCE.md`. Original `AEF-006`,`AEF-007`,`AEF-019`,`AEF-024`. |
| Root cause | `SKILLS_CSV` omitted from inspection guard; `activate-skills` dispatched before `ai_validate_target`; conflict message uses `ai_count_conflicts` not hard-vs-soft; docs not generated from behavior; test not isolated. |
| Proposed solution | Add `-n "$SKILLS_CSV"`; reject install modifiers on inspection actions incl `--list-skills`,`--activate-skills`; `ai_validate_target "$TARGET"` before funnel incl non-TTY; distinguish `CONFLICT` vs `CONFLICT_HARD` wording; document short-circuit; print real activation conditions or fix wording; use temp fixture. No Phase1 journal changes. |
| Files likely to change | `bin/agentic-init`, `lib/skills.sh`, `tests/*`, docs. |
| Dependencies | Phase1 closed. `AEF-001`,`AEF-005`; `P2-07` test reliability recommended but not required for small regressions. `P2-03` separate. |
| Regression tests | invalid combos exit2; `--check --skills`, `--status --skills`, `--list-skills --skills`, `--dry-run`,`--force`,`--with`,`--clear-integrations`,`--no-hooks`; `--activate-skills` missing/non-dir/unwritable exit4 no files; non-TTY no hang; hard conflict message; `--help/--version` order; `--list-skills` output; no real repo mutation. |
| Acceptance criteria | invalid combos usage2; target preflight4 no creation; no contradictory help; snapshot unchanged. |
| Rollback | revert CLI + docs + tests; no schema/data changes; no generated state cleanup needed. |
| Risk | Low-Medium. Must not reject previously allowed `--activate-skills` non-TTY read-only listing without explicit decision; preserve `FKI-011`. |

### `P2-02` plan/apply symlink parent (`AEF-008`)

| Field | Content |
|---|---|
| Finding ID | `AEF-008`. Severity Medium. |
| Problem | `--dry-run` reports CREATE for symlinked parent; real applies `ai_ensure_parent` rejects symlink + rolls back. |
| Evidence / affected files | `lib/installer.sh` `ai_plan_install`, `ai_recorded_path_has_symlink`, `ai_ensure_parent`, `ai_plan_add CONFLICT_HARD`, `ai_plan_update_orphans`; `bin/agentic-init` dry-run; tests `p8-targets`, `p8-existing-files`. `AEF-008`. |
| Root cause | planner doesn't check symlinked parent components before recording CREATE; apply checks. |
| Proposed solution | plan-time `CONFLICT_HARD` for symlinked parent; don't write; dry-run + real same. No changes to Phase1 `ai_journal_validate`. |
| Files likely to change | `lib/installer.sh`, tests, docs. |
| Dependencies | `P2-07`; preserve `REV-SYMLINKED-MANIFEST-RECOVERY`, backup containment. |
| Regression tests | docs symlink parent absent dest dry-run exit5/6 + `CONFLICT_HARD`; real refuses no writes; no orphan bypass; symlinked `.agentic` unaffected; user symlink not followed; valid non-symlink unaffected. |
| Acceptance criteria | dry-run and real agree; no writes through symlink. |
| Rollback | revert planner + tests. |
| Risk | Medium; overrejecting safe symlinks would be breaking; test both. |

### `P2-03` skill install/remove integrity (`AEF-009`,`AEF-015`)

| Field | Content |
|---|---|
| Finding ID | `AEF-009` Medium; `AEF-015` Medium. |
| Problem | uninstall leaves `.agentic/SKILLS.md`; `--skills` + profile without skill entries records phantom skill not installed. |
| Evidence / affected files | `lib/installer.sh` `ai_apply_plan`, `ai_plan_install`, `ai_plan_update_orphans`, `ai_uninstall`; `lib/skills.sh`; `lib/manifest.sh`; `profiles/minimal.json`; `tests/skills`, `tests/updater`, `tests/profiles`. `AEF-001`,`AEF-005`,`AEF-009`,`AEF-015`. |
| Root cause | `SKILLS.md` not in uninstall backup/remove; `ai_manifest_add_skill` called from `skills_csv` without checking filtered `.agents/skills/<id>/SKILL.md` survived. |
| Proposed solution | choose backup+remove `.agentic/SKILLS.md` on `--remove` OR document retain; prefer backup+remove; only record skills whose `SKILL.md` is in final plan; reject `--skills` if profile has no skill entries. Keep manifest `id`+`enabled`. |
| Files likely to change | `lib/installer.sh`, `lib/skills.sh`, `lib/manifest.sh`, `bin/agentic-init`, tests, docs. |
| Dependencies | `P2-01`,`P2-07`; Phase1 skills persistence + recovery. `P2-05` separate advisory. |
| Regression tests | minimal+`--skills` no phantom; manifest count==installed SKILL.md; update sticky disabled; `--remove` `SKILLS.md` backed up + removed; retry; `FKI-011` no external; `REV-*` journal tests still pass. |
| Acceptance criteria | no phantom; no leftover managed advisory; `--status` consistent; backups retained. |
| Rollback | revert; no destructive cleanup. |
| Risk | Medium. `AEF-009` requires backward-compatible decision. |

### `P2-04` detection correctness (`AEF-010`,`AEF-011`,`AEF-020`,`AEF-021`, doc `AEF-013`)

| Finding ID | `AEF-010` Medium; `AEF-011` Medium; `AEF-020` Low; `AEF-021` Low; `AEF-013` Medium for detection docs. |
|---|---|
| Problem | literal `file[word]` false workspace; symlinked target root unknown; workspace confidence sum overstates; `AI_DETECT_MAX_DEPTH=4` undocumented. |
| Evidence / affected files | `lib/detector.sh` `ai_detection_signal`, `ai_detection_report`, `ai_canonical_path`, `ai_confidence`, `AI_DETECT_MAX_DEPTH`, workspace scoring; `config/detection.json` `workspace_markers`, `package.json[workspaces]`, `Cargo.toml[workspace]`; `lib/validator.sh`; `docs/CLI.md`; `tests/detector`. `AEF-004`,`AEF-010`,`AEF-011`,`AEF-020`,`AEF-021`. |
| Root cause | `grep -Fq`; target root not canonicalized; workspace confidence sum vs max; no doc/truncation notice. |
| Proposed solution | parse structural keys `"workspaces"`/`[workspace]`, not prose; canonicalize accepted target root `cd -P`; workspace confidence max (or document aggregate); document depth + `--detect-depth N` or truncation. Evidence-only. |
| Files likely to change | `lib/detector.sh`, `lib/validator.sh`, `config/detection.json`, `bin/agentic-init`, `tests/detector`, docs. |
| Dependencies | `P2-07`; `P2-06` docs; `P2-05` separate `AEF-012`. |
| Regression tests | prose negative; positive workspaces; symlink canonical + display path identical; weak infra not high; deep fixture; `AEF-004` 8 IDs still; backward `node`/`python`; no target writes. |
| Acceptance criteria | no false positive; symlink canonical same evidence; confidence docs match; depth visible. |
| Rollback | revert detector + config + docs. |
| Risk | Medium; confidence semantics could break consumers; version decision needed if breaking. No auto profile selection. |

### `P2-05` installed adapter/hook/advisory truth (`AEF-012`,`AEF-014`,`AEF-018`,`FKI-011`,`AEF-002`,`AEF-005` notes)

| Field | Content |
|---|---|
| Finding ID | `AEF-012` Medium; `AEF-014` Medium; `AEF-018` Medium; `FKI-011` deferred declaration-only; `AEF-002` live runtime note; `AEF-005` external validator note. |
| Problem | installed `detect-stack.sh` diverges; `.agent/hooks` contradicts Git hooks; `SKILLS.md` external suggestions no `--with` but docs say only `INTEGRATIONS.md`; `FKI-011` no auto-install. |
| Evidence / affected files | `framework/scripts/detect-stack.sh`, `adapters/claude-code/CLAUDE.md`, `framework/docs/AGENT_WORKFLOW.md`, `lib/hooks.sh`, `docs/PROFILES.md`, `lib/skills.sh` `ai_suggest_integrations_for_skills`, `lib/installer.sh`, `lib/integrations.sh`, `config/integrations.json`, `docs/CLI.md`, `framework/docs/CLI_REFERENCE.md`, `adapters/*`. |
| Root cause | legacy divergent script; stale hook path; advisory suggestions not gated; docs contradict `FKI-011`. |
| Proposed solution | `detect-stack.sh` thin wrapper `agentic-init --detect "$ROOT"` (or shared detector), remove hardcoded signals; hooks `git -C "$target" rev-parse --git-path hooks`; suggestions opt-in `--with`-related advisory OR docs explicitly describe `SKILLS.md`; keep no external download/install/execute. Live Claude/Kilo/Skills checks separate not invented. |
| Files likely to change | `framework/scripts/detect-stack.sh`, `adapters/claude-code/CLAUDE.md`, `framework/docs/AGENT_WORKFLOW.md`, `lib/skills.sh`, `docs/*`, tests. |
| Dependencies | `P2-06`; `P2-01`; `P2-04`; Phase1 `AEF-002`,`FKI-011`. |
| Regression tests | same target both interfaces identical; no hardcoded list; no `.agent/hooks`; hook files at Git path; no external tool artifacts; suggestions contract; full/enterprise adapters; `validate-docs`. |
| Acceptance criteria | one detector truth; hook path truth; advisory boundary docs+tests; `FKI-011` intact. |
| Rollback | revert script + docs + advisory + tests. |
| Risk | Medium. Changing `SKILLS.md` external suggestions needs doc decision; not data-loss. |

### `P2-06` docs/profile truth + metadata (`AEF-013`,`AEF-014`,`AEF-022`,`AEF-023`,`AEF-024`,`AEF-016` doc counts,`AEF-005`)

| Field | Content |
|---|---|
| Finding ID | `AEF-013` Medium; `AEF-014` Medium; `AEF-022` Low; `AEF-023` Low; `AEF-024` Low; `AEF-016` Medium; `AEF-005` external note. |
| Problem | stale suite counts/profile descriptions; CLI reference misses flags; hook path; architect read-only claim; inert `adapters`; duplicate bodies; help/list wording. |
| Evidence / affected files | `docs/RELEASE_READINESS.md`, `docs/ARCHITECTURE.md`, `docs/ENVIRONMENT.md`, `docs/PROFILES.md`, `framework/docs/KNOWN_ISSUES.md`, `framework/docs/CHANGELOG.md`, `framework/docs/CLI_REFERENCE.md`, `adapters/opencode/README.md`, `adapters/opencode/agents/architect.md`, `profiles/*.json`, `lib/profiles.sh`, `config/manifest.json`, `adapters/*`, `bin/agentic-init`, `lib/skills.sh`. |
| Root cause | docs not generated from actual runner/manifests; metadata not consumed. |
| Proposed solution | regenerate counts from `tests/run-tests.sh` output + `agentic-init --check`; correct profiles; sync CLI; hook truth; accurate architect; consume `adapters` metadata or remove it; document duplicate canonical+installed bodies or drop; short-circuit + activation wording. No historical audit edits. |
| Files likely to change | docs + `lib/profiles.sh` if removing inert metadata + profiles + tests. |
| Dependencies | `P2-05`,`P2-07`,`P2-08`,`P2-01`. |
| Regression tests | doc assertions suite/profile counts; no `.agent/hooks`; permissions match; metadata behavior or removal; installed validator; no stale `AEF-013`. |
| Acceptance criteria | docs SSoT; no contradictions; no user behavior change unless separate decision. |
| Rollback | revert docs + profile metadata + tests. |
| Risk | Low-Medium; `AEF-023` backward compat decision. |

### `P2-07` test reliability (`AEF-016`, `AEF-017` test parts, `AEF-024`)

| Field | Content |
|---|---|
| Finding ID | `AEF-016` Medium; `AEF-017` Medium; `AEF-024` Low. |
| Problem | hardcoded registration; `file_lacks` passes missing; weak no-write; `grep -c`; no PTY interactive; no failure paths; eval; `/bin/cp`; real repo target. |
| Evidence / affected files | `tests/run-tests.sh`, `tests/test-lib.sh`, `tests/installer/p3-install.sh`, `tests/installer/p8-existing-files.sh`, `tests/updater/p7-update.sh`, `tests/detector/p4-detect.sh`, `tests/profiles/p8-switches.sh`, `tests/skills/skills-funnel.sh`, `tests/installer/p3-journal-failclosed.sh`. |
| Root cause | tests can pass when expected file/operation missing; snapshots not content-aware; manual registration. |
| Proposed solution | auto-discover suites (or manifest + test); `file_lacks` fail missing; content hashes; no eval; portable cp; temp fixture; PTY `script(1)` tests with fallback; negative tests. Keep Phase1 failure-injection tests. |
| Files likely to change | `tests/*`, `tests/test-lib.sh`, `tests/run-tests.sh`. |
| Dependencies | `P2-01`,`P2-02`,`P2-03`,`P2-04`,`P2-08`. |
| Regression tests | remove assertion causes fail; no false-positive self-tests; interactive disable; unwritable; modified hooks no force; hard conflicts; installed manifest validation; `AEF-P1` not weakened; minimal env. |
| Acceptance criteria | suite fails on regression; no real repo mutation; portable. |
| Rollback | revert test harness. |
| Risk | Medium; test churn; don't weaken tests to pass. |

### `P2-08` cross-platform + toolchain (`AEF-017`,`FKI-008`,`FKI-010`,`FKI-013`, `AEF-002` live,`AEF-005` live)

| Field | Content |
|---|---|
| Finding ID | `AEF-017` Medium; `FKI-008`,`FKI-010`,`FKI-013`; live runtime notes. |
| Problem | Linux/Bash5 only; empty arrays Bash3.2; GNU/BSD differences; `shellcheck` not used; no macOS/WSL/Windows CI; live Claude/Skills not tested. |
| Evidence / affected files | `lib/*.sh`, `bin/agentic-init`, `tests/*`, `docs/RELEASE_READINESS.md`, `docs/ENVIRONMENT.md`, `framework/docs/KNOWN_ISSUES.md`, `.github/workflows`. |
| Root cause | not tested on other shells/platforms; portability claims unverified. |
| Proposed solution | Bash3.2-safe empty arrays; portable `find/grep/stat`; remove `eval`; parameterize `cp`; CI Linux+macOS/BSD; minimal env; `shellcheck` if adopted (not silently); no claim until evidence. `FKI-011` unaffected. Live Claude optional separate. |
| Files likely to change | `lib/*.sh`, `bin/agentic-init`, `tests/*`, CI, docs. |
| Dependencies | `P2-07`,`P2-06`; no Phase1 production deployment. |
| Regression tests | full + minimal on Bash3.2 + macOS/BSD + WSL/Windows if scoped; `shellcheck`; paths spaces; symlink; no regressions. |
| Acceptance criteria | evidence per platform; no silently claimed support; minimal env green. |
| Rollback | revert portability + CI + docs. |
| Risk | High platform scope; approval required for CI/architecture? Not change production. |

### `P2-09` optional hardening (`ai_rollback` verified restoration)

| Field | Content |
|---|---|
| Finding ID | `P2-09` non-original; Phase1 non-blocking `ai_rollback`. Not `AEF-*`. |
| Problem | non-SIGKILL `ai_rollback` `cp -p` + `rm` no hash verify. |
| Evidence / affected files | `lib/installer.sh` `ai_rollback`, `ai_recovery_restore_backup`, `ai_create_backup`, `ai_apply_plan`. Phase1 `AEF-P1-R4` scope notes. |
| Root cause | separate rollback not reusing verified helper. |
| Proposed solution | reuse `ai_recovery_restore_backup` semantics; no behavior break. Only after `P2-07`. |
| Files likely to change | `lib/installer.sh`, `tests/installer`. |
| Dependencies | `P2-07`; Phase1 `REV-*`; not blocker. |
| Regression tests | injected `cp` success-but-no-copy; hash mismatch; rename failure; backup retained; no silent success; retry. |
| Acceptance criteria | verified restoration before backup removal; no weakening. |
| Rollback | revert. |
| Risk | Medium. |

---

## 8. Dependency Matrix

| Batch | Depends on | Unblocks | Notes |
|---|---|---|---|
| `P2-07` test reliability | Phase1 closed | all batches | can start first; no production behavior. |
| `P2-01` CLI safety | Phase1; `P2-07` recommended | `P2-03`,`P2-05`,`P2-06` | independent small. |
| `P2-02` symlink planner | `P2-07`; Phase1 symlink protections | `P2-03`? no direct | highest reliability. |
| `P2-03` skills integrity | `P2-01`,`P2-07`; Phase1 skills + recovery | `P2-05`,`P2-06` | no external tools. |
| `P2-04` detection | `P2-07`; `P2-06` docs; `P2-05` separate | `P2-06` | preserve `AEF-004`. |
| `P2-05` adapters/hooks/advisory | `P2-01`,`P2-04`,`P2-06`,`P2-07`; Phase1 `AEF-002`,`FKI-011` | `P2-06` | no live runtime invented. |
| `P2-06` docs/profile | `P2-05`,`P2-07`,`P2-08` | release docs | no historical edits. |
| `P2-08` cross-platform | `P2-07`,`P2-06` | release readiness | production still NOT READY. |
| `P2-09` rollback hardening | `P2-07` | optional | not blocker. |

Shared root causes: docs-not-generated; tests-can-false-positive; divergent duplicate sources (`detect-stack.sh`, profile metadata, skills state, adapter hooks); symlink containment (`AEF-008`,`AEF-011`,`REV-SYMLINKED...`); generated `SKILLS.md` lifecycle (`AEF-009`,`AEF-015`,`AEF-018`,`AEF-001`). 

---

## 9. Prioritized Implementation Sequence

1. **`P2-07` test reliability first.**
2. **`P2-02` symlink planner.**
3. **`P2-01` CLI safety.**
4. **`P2-03` skills integrity.**
5. **`P2-04` detection correctness.**
6. **`P2-05` installed adapter + hook + advisory truth.**
7. **`P2-06` docs/profile truth.**
8. **`P2-08` cross-platform + toolchain.**
9. **`P2-09` optional `ai_rollback` hardening.**

Stop after each batch; require independent review; no broad rewrites. 

---

## 10. Test Strategy

### Per batch

- Regression test fails before fix + passes after. 
- No test weakening. No deleting tests. 
- Snapshot before/after: recursive files + symlinks + contents + targets; no mutation on failure. 
- Phase1 `AEF-P1-R4..R7`, `REV-JOURNAL-FAILCLOSED`, `REV-SYMLINKED-MANIFEST-RECOVERY`, backup provenance, orphan hashes, safe temp tests must remain green.
- Isolated temp targets only; no destructive recovery on original repo.
- Docs tests compare docs vs actual output/manifests.
- PTY tests for `--activate-skills` with fallback if `script(1)` unavailable; no hang `< /dev/null`.
- Detection fixtures negative + positive; no writes.
- Adapter validator on temp full/enterprise; no external tool execution; `FKI-011`.
- Cross-platform tests before claims; no invented results.

### Required commands (future implementation; not run as changes now)

```bash
bash tests/run-tests.sh
env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh
bash -n bin/agentic-init lib/*.sh tests/*.sh tests/*/*.sh
bash bin/agentic-init --check
git diff --check
# copied installed validator in temp full install:
bash "$T/scripts/validate-docs.sh" "$T"
# Phase 1 retained:
bash tests/installer/p3-interrupted-install.sh
bash tests/installer/p3-journal-failclosed.sh
bash tests/installer/p3-rollback.sh
```

---

## 11. Verification and Release-Gate Checklist

### Phase 2 batch gate (every batch)

- [ ] explicit approval to implement.
- [ ] original audit + remediation + Phase1 reviews read; historical not modified.
- [ ] evidence + root cause confirmed; no silent assumption.
- [ ] minimal change; no unrelated modules; no broad rewrite.
- [ ] backward compatibility or documented decision.
- [ ] regression tests added; real assertions; no false positives; no real-repo mutation.
- [ ] `bash tests/run-tests.sh` exit0.
- [ ] minimal-env suite exit0.
- [ ] `bash -n ...` clean.
- [ ] `bash bin/agentic-init --check` PASS.
- [ ] `git diff --check` clean.
- [ ] copied installed validator PASS.
- [ ] Phase1 `R4–R7`, `REV-*`, backup/provenance/fail-closed tests PASS.
- [ ] docs synchronized; no historical edit; no `FKI-011` auto-install.
- [ ] rollback verified.
- [ ] independent review; findings addressed.

### Release gates (not Phase1 production approval)

- [ ] all Phase2 scoped findings addressed or explicitly deferred with rationale + risk.
- [ ] no unresolved Critical/High; no silent drops.
- [ ] full + minimal + syntax + integrity + diff + installed validator + independent review.
- [ ] docs counts regenerated.
- [ ] hook path truth; adapter truth; `AEF-018`/`FKI-011`.
- [ ] cross-platform evidence before any non-Linux claim; `shellcheck` if adopted.
- [ ] no production deployment without explicit approval.
- [ ] **`Production Readiness: NOT READY` until separate release review.**

---

## 12. Risks and Open Questions

### Risks

- `P2-02`,`P2-03`,`P2-04`,`P2-08` can interact; order + independent review needed.
- `AEF-008` vs Phase1 symlink recovery: don't conflate planner parent with `.agentic/TRANSACTION`.
- `AEF-009` remove + backups; no destructive cleanup without provenance.
- `AEF-010` structural parse robustness.
- `AEF-012` wrapper vs remove `detect-stack.sh` backward compat.
- `AEF-014` actual Git hooks path.
- `AEF-016` test auto-discover could hide; add meta-test.
- `AEF-017` platform; don't claim.
- `AEF-018` `FKI-011`.
- `AEF-023` metadata backward compat.
- `P2-09` not original.

### Open questions (not blockers for this planning doc; need decision before those tasks)

1. `AEF-009`: backup+remove `.agentic/SKILLS.md` vs document retained? Recommendation: backup+remove.
2. `AEF-015`: reject `--skills` when profile has no skills vs silently no-op? Recommendation: reject invalid selection; do not record phantom.
3. `AEF-018`: suggestions behind explicit opt-in vs correct docs to say `SKILLS.md` suggestions are advisory without `--with`? Must keep no external auto-install. Recommendation: clarify advisory; suggestions not permission.
4. `AEF-012`: wrapper vs remove `detect-stack.sh`. Recommendation: thin wrapper for backward compat.
5. `AEF-020`: max confidence vs document sum. Recommendation: max + documented versioned semantics.
6. `AEF-021`: `--detect-depth N` vs env-only + truncation. Recommendation: document env + emit truncation; optional flag.
7. `AEF-023`: consume `adapters` metadata vs remove. Recommendation: remove if unused; no silent drift.
8. `AEF-017`: scope platforms. Recommendation: Linux + macOS/BSD + Bash3.2 tests before claims; no Windows claim unless tested.
9. `AEF-002`/`AEF-005`: live Claude + external `skills-ref`. Recommendation: separate `NOT TESTED`; not Phase1 blocker.
10. `AEF-013` docs generated. Recommendation: generated checks.
11. Phase1 condition `production NOT READY`. Not a question.

---

## 13. Phase 1 Gate Summary

- **Phase 1 gate:** `APPROVED WITH CONDITIONS` via `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md`.
- **Authoritative review:** `docs/reviews/2026-11-29-phase1-final-approval-rereview-2.md`.
- **Historical preserved:** `...2026-11-28...NOT APPROVED`, `...2026-11-29-phase1-final-rereview.md NOT APPROVED`, `...rereview-2` supersedes; no historical edit.
- **Remaining finding counts:** 0 Critical, 0 High, 13 Medium, 6 Low = 19.
- **Phase 1 not re-planned.**
- **Production Readiness:** `NOT READY`.
- **Implementation:** not started. Wait for explicit approval.

*End of planning document.*