# Independent Engineering Audit — Agentic Engineering Framework

**Audit date:** 2026-11-27
**Auditor role:** Independent Principal Engineer / Software Quality Auditor
**Repository state:** branch `feat/skills-funnel`, commit `dabccbcfee00ae3898715da47313304a1859c443`, clean working tree (`git status --porcelain` returned 0 entries before and after all work)
**Method:** static inspection of source, manifests, adapters, tests and docs; empirical CLI probes executed only against isolated copies under `/tmp/opencode/audit-20261127`; no source, config, test or documentation file was modified except the creation of this report.
**Toolchain observed:** GNU bash 5.3.9, git 2.53.0, `sha256sum`, `jq`, `python3` available; `shellcheck` not installed.

---

## 1. Executive Summary

The framework has a coherent manifest-driven installer with strong baseline safety mechanisms: conflict gating, hash-verified backups, managed-block preservation, profile cross-validation, symlink rejection in backup/removal paths, and declaration-only external integrations. The complete test suite passes in an isolated copy (23 suites, 719 asserted passes, 0 failures), including a minimal-environment run.

However, the project is **not release-ready**. Four advertised behaviors are demonstrably broken or materially incomplete:

1. The interactive skill funnel cannot disable skills — a user selecting `[D]isable` still gets `Enabled: true` and an unchanged manifest.
2. The generated Claude Code adapter suppresses the canonical `AGENTS.md` under Claude Code's default instruction loading.
3. A SIGKILL during apply leaves framework files on disk with no installation manifest; the CLI reports "not installed" while files exist.
4. `--detect` has no rules for the requested frameworks/databases (Next.js, React, Django, DRF, FastAPI, Express, PostgreSQL, Redis); it reports only broad ecosystem buckets.

Additionally, all nine skill frontmatter `name` values violate the portable Agent Skills/Kilo naming specification, and several docs describe behavior that the code does not implement.

**Findings:** 0 Critical, 5 High, 13 Medium, 6 Low. No production-ready claim is made.

---

## 2. Architecture Assessment

### 2.1 Installer (`bin/agentic-init`, `lib/*.sh`)

The installer separates inspection (`--check`, `--status`, `--detect`, listings) from mutating actions (`install`, `update`, `remove`). It builds a complete in-memory plan (`lib/installer.sh:82-166`), validates profiles against the inventory (`lib/profiles.sh:61-176`), stages rendered content in a temporary directory, checks conflicts, then applies with per-file backups and rollback (`lib/installer.sh:414-461`, `464-684`). Exit codes are centralized in `lib/common.sh:5-11` and used consistently in tested paths.

Verified good properties:

- Fresh install, upgrade, downgrade and repeated install behave deterministically; repeated install produced an identical content hash.
- Existing user files block installation with exit 5; `--force` backs them up and the backup hash matches the original.
- Modified owned files block uninstall with exit 5; `--remove --force` backs them up before removal.
- User content outside managed markers survives update and strip operations.
- Malicious `../` profile destinations are rejected with exit 6 and no escape file is created.
- Backup paths are constrained inside `.agentic/backups` and symlinks in source/destination paths are rejected (`lib/backup.sh:51-134`, `lib/installer.sh:168-181`, `378-399`).

Weak points: no signal handlers (AEF-003), plan/apply divergence for a symlinked parent (AEF-008), inspection guard omits `--skills` (AEF-006), and `--activate-skills` bypasses target validation (AEF-007).

### 2.2 Framework and adapters

Canonical agent bodies live in `framework/agents/*.md`; tool-specific frontmatter lives in `adapters/{claude-code,opencode,kilo-code}/agents/*.md`, each embedding a single `<!-- agentic-init:include framework/agents/<role>.md -->` marker expanded at install time (`lib/render.sh:72-115`). This avoids source-level duplication of agent prose but produces three installed copies per role. The profile `adapters` metadata (e.g. `profiles/full.json:6`) is not read by `lib/profiles.sh`; actual adapter files are selected through inventory/profile entries.

Contradictions found: Claude adapter points to `.agent/hooks/` while the installer uses Git's hooks path; the installed legacy detector disagrees with `--detect`; installed documentation understates suite count and describes core profile contents incorrectly.

### 2.3 Profiles

Empirical install counts match manifests exactly: minimal 5, core 44, full 80, enterprise 83 files. No duplicate destinations. Cumulative containment `minimal ⊂ core ⊂ full ⊂ enterprise` holds. Upgrade and downgrade reconcile orphans; a downgrade dry-run listed `ORPHAN_REMOVE` actions and a real downgrade returned to 5 files. Profile isolation is sound except for phantom skill declarations when `--skills` is combined with `minimal` (AEF-015).

---

## 3. Critical Findings

**No Critical (P0) findings were confirmed.** No evidence of arbitrary code execution from the installer, network installation, hash-verified backup corruption, or exploitable path traversal was found in the tested scenarios. The highest-impact confirmed defects are recorded as High below.

---

## 4. High Priority Findings

### AEF-001 — Skill enable/disable is nonfunctional
- **Severity:** High
- **Files:** `lib/skills.sh:88-93`, `lib/skills.sh:164-163`, `lib/skills.sh:237-250`, `lib/installer.sh:642-662`, `bin/agentic-init:51`, `docs/CLI.md:16`, `docs/CLI.md:63`
- **Evidence:** `ai_write_skills_doc` hardcodes `enabled="true"` (`lib/skills.sh:89`) and receives only skill IDs (`lib/skills.sh:247`). `ai_apply_plan` writes every recorded skill as `"true"` (`lib/installer.sh:647`, `659`). Interactive probe with a real TTY: chose `d` for `backend-api`; transcript showed `→ disabled`, but `.agentic/SKILLS.md` contained `- Enabled: true` and `jq -c '.skills'` remained `[{"id":"backend-api","enabled":true},{"id":"code-review","enabled":true}]`.
- **Impact:** The advertised enable/disable feature silently lies to users; no `--update` can persist a disabled state. Audit/documentation of active skills is wrong.
- **Recommended fix:** Thread the `id|enabled` pairs from the funnel into `ai_write_skills_doc` and the installed manifest; make the manifest the source of truth for enabled state; remove or implement the "persist on next `--update`" instruction.
- **Verification criteria:** Choosing `[D]isable` writes `"enabled":false` to the manifest and `Enabled: false` to `SKILLS.md`; a subsequent `--update` preserves it; an automated pty-based regression asserts the exact values.

### AEF-002 — Claude adapter suppresses the canonical `AGENTS.md`
- **Severity:** High
- **Files:** `adapters/claude-code/CLAUDE.md:3-4`, `config/manifest.json:52`, official Claude Code memory documentation
- **Evidence:** The adapter says `> **Read [`AGENTS.md`](AGENTS.md) first...**` rather than using an import. Claude Code's docs state: "An `AGENTS.md` and a `CLAUDE.md` ... Claude reads your `CLAUDE.md` files only" and "A `CLAUDE.md` that tells Claude in words to read `AGENTS.md`: Claude sees `AGENTS.md` only if it decides to open the file. ... replace the sentence with an `@AGENTS.md` import" (https://code.claude.com/docs/en/memory). Full/enterprise profiles install both files.
- **Impact:** In a full/enterprise install, the project's canonical engineering contract, approval matrix and quality gates may never enter Claude Code's session context.
- **Recommended fix:** Put `@AGENTS.md` at the top of `adapters/claude-code/CLAUDE.md` and keep only genuinely Claude-specific rules below it.
- **Verification criteria:** In a Claude Code session, `/context all` lists `AGENTS.md` content as loaded; a source test asserts the import line exists and the prose-only instruction is gone.

### AEF-003 — Interrupted installations leave inconsistent state
- **Severity:** High
- **Files:** `bin/agentic-init:1-478`, `lib/installer.sh:19-36`, `414-461`, `464-684` (no `trap` declarations anywhere in `bin/` or `lib/`)
- **Evidence:** A PATH-shim injected `kill -9 "$PPID"` on the 95th `cp` during a full-profile apply. Result: exit 137, 22 framework files on disk, **no** `.agentic/manifest.json`, no backup files, and `--status` reported `... not installed (no .agentic/manifest.json)`. A kill during staging (6th `cp`) left 0 target files. A subsequent retry without `--force` returned 0 and converged because the orphaned files matched desired hashes, but the intermediate inconsistent state is real and unmarked.
- **Impact:** Monitoring/status tools see "not installed" while framework files exist; users cannot tell whether a retry, rollback or manual cleanup is required. Retry convergence is incidental, not guaranteed by a recovery design.
- **Recommended fix:** Add `trap` handlers for INT/TERM/EXIT with idempotent rollback; write an explicit in-progress marker or journal; document and test a `--recover` path; make the manifest the atomic commit point.
- **Verification criteria:** Kill at multiple staging/apply points; each run either rolls back to the prior state or reports `interrupted` with a safe, tested recovery command; no orphaned files remain untracked by state.

### AEF-004 — Detection registry lacks requested framework/datastore rules
- **Severity:** High
- **Files:** `config/detection.json:6-17`, `lib/detector.sh:212-223`
- **Evidence:** Rules are only `node`, `python`, `php`, `go`, `rust`, `ruby`, `dotnet`, `jvm`, `infra`, `scripts`. Empirical `--detect` results: Next.js → `node ... high (score 7)`; React → `node ... high (score 5)` with no React identity; Django and DRF produced identical `python ... score 5`; FastAPI → `python`; Express → `node`; PostgreSQL and Redis produced no corresponding stack at all (only `python`/`node`/`infra`). `next.config.*:2` is generic Node evidence, not a Next.js rule.
- **Impact:** High-confidence broad labels are mistaken for framework facts; database evidence is invisible. Downstream profile/ADR decisions cannot rely on detection for the requested stacks.
- **Recommended fix:** Add explicit rule rows using the existing `file[keyword]:weight` syntax for `nextjs`, `react`, `django`, `drf`, `fastapi`, `express`, `postgres`, `redis`; extend the matcher for multiple keywords per file if required; add fixtures asserting exact stack IDs.
- **Verification criteria:** Each of the eight fixtures emits its specific stack ID and evidence path with the documented confidence; empty/unknown projects still emit `unknown`/`TBD`.

### AEF-005 — Skill frontmatter violates Agent Skills/Kilo naming rules
- **Severity:** High
- **Files:** `framework/skills/*/SKILL.md:2` (all nine), `framework/scripts/validate-docs.sh:136-146`, `lib/skills.sh:10-20`
- **Evidence:** Every skill uses Title Case with spaces, e.g. `framework/skills/code-review/SKILL.md:2` is `name: Code Review`; `framework/skills/backend-api/SKILL.md:2` is `name: Backend API Development`. The Agent Skills specification requires `name` to contain lowercase letters/numbers/hyphens, be 1–64 chars and match the parent directory (https://agentskills.io/specification). Kilo's skills documentation repeats the lowercase/hyphen and name-matching constraints. `validate-docs.sh` checks only that `name:` and `description:` exist and that the directory name is kebab-case; it never validates the `name` value.
- **Impact:** The installed `.agents/skills/<id>/SKILL.md` files are not portable to strict Agent Skills implementations, including Kilo's documented format; OpenCode is unaffected because it derives IDs from paths.
- **Recommended fix:** Change all nine `name:` values to their directory IDs; extend `validate-docs.sh` to compare `name` with the directory and enforce the character set.
- **Verification criteria:** `skills-ref validate` (or the project validator) passes for all nine skills, and a negative test rejects a mismatched or uppercase `name`.

---

## 5. Medium Priority Findings

### AEF-006 — `--skills` omitted from inspection-modifier guard
- **Severity:** Medium
- **Files:** `bin/agentic-init:235-241`, `docs/CLI.md:21`
- **Evidence:** The guard checks `DRY_RUN`, `FORCE`, `HOOKS_ENABLED`, `INTEGRATIONS_CSV`, `CLEAR_INTEGRATIONS` but not `SKILLS_CSV`. Probes: `--check --skills backend-api` → exit 0; `--status <target> --skills debugging` → exit 0; `--list-skills --skills debugging` → exit 0, although docs say install modifiers with inspection actions are usage errors (2). Error text at `bin/agentic-init:227` also omits `--list-skills`, `--activate-skills` and `--skills`.
- **Impact:** Misleading success for invalid combinations; no usage error where documented.
- **Recommended fix:** Add `-n "$SKILLS_CSV"` to the guard condition and include all action/option names in the error message.
- **Verification criteria:** Each combination exits 2 with an error naming the offending flags.

### AEF-007 — `--activate-skills` bypasses target preflight
- **Severity:** Medium
- **Files:** `bin/agentic-init:308-318`, `lib/skills.sh:68-73`, `docs/CLI.md:3`, `framework/docs/CLI_REFERENCE.md:156`
- **Evidence:** The `activate-skills` case calls `ai_activate_skills_funnel` directly; unlike `status`/`detect`/install it never calls `ai_validate_target`. A non-TTY probe against `/tmp/opencode/audit-20261127/probes/does-not-exist` exited 0 after listing skills. `ai_write_skills_doc` calls `mkdir -p "$state_dir"`, so a TTY run would create the missing target's `.agentic` directory.
- **Impact:** Documented exit 4 preflight does not occur for this mutating action; writes can occur outside the documented target contract.
- **Recommended fix:** Call `ai_validate_target "$TARGET"` before dispatching the funnel, including the non-interactive fallback.
- **Verification criteria:** Missing, non-directory and unwritable targets all exit 4 with no files created.

### AEF-008 — Dry-run and real install diverge for a symlinked parent
- **Severity:** Medium
- **Files:** `lib/installer.sh:378-399` (`ai_ensure_parent`), `lib/installer.sh:82-166` (plan stage), `bin/agentic-init:407-430`
- **Evidence:** With `docs` symlinked to a real directory and `docs/TASKS.md` absent, `--dry-run --profile minimal` exited 0 and printed five `CREATE` actions with `conflict=0`. The real install exited 1 with `symlink in destination path: docs` and rolled back (0 files created under the linked directory).
- **Impact:** The documented guarantee that dry-run shows the plan a real run applies is false for this class of path; users may approve a plan that cannot execute.
- **Recommended fix:** Detect symlinked parent components during planning and record a hard conflict, matching the apply-time check.
- **Verification criteria:** Dry-run for a symlinked parent exits 5/6 with a `CONFLICT_HARD` record; real install refuses before any write.

### AEF-009 — Uninstall leaves generated skills state and ambiguous status
- **Severity:** Medium
- **Files:** `lib/installer.sh:810-816`, `bin/agentic-init:320-341`, `lib/skills.sh:67-69`
- **Evidence:** After a core install with `--skills code-review --with graphify` and a successful `--remove`, `.agentic/SKILLS.md` remained. The uninstall code backs up/removes only `.agentic/manifest.json` and `.agentic/INTEGRATIONS.md`. `--status` then printed `.agentic exists without a readable manifest`.
- **Impact:** "Remove an installation" leaves framework-generated advisory content; status is ambiguous rather than `not-installed`. Backups are retained by design, but SKILLS.md is not documented as retained.
- **Recommended fix:** Back up and remove `.agentic/SKILLS.md` on uninstall, or explicitly document it as user-retained state and change status wording accordingly. Add a regression test.
- **Verification criteria:** After `--remove`, no framework-managed advisory file remains unless deliberately retained; `--status` reports a consistent state.

### AEF-010 — Literal substring creates false high-confidence monorepo marker
- **Severity:** Medium
- **Files:** `lib/detector.sh:94-100`, `config/detection.json:19`
- **Evidence:** A fixture whose `package.json` contained only `"description":"workspaces are not used here"` produced `Workspace marker: high confidence (package.json)` and `Layout: monorepo (confidence: high, workspaces: 0, stacks: 1)`. The matcher uses `grep -Fq -- "$keyword"`.
- **Impact:** A single-project repo can be reported as a high-confidence monorepo with zero workspaces.
- **Recommended fix:** Parse structural keys (`"workspaces"\s*:` for JSON, `^\[workspace\]` for Cargo) or require corroborating workspace directories.
- **Verification criteria:** Negative fixture with the word in prose reports `single`/`unknown`; positive manifest keys still report high confidence.

### AEF-011 — Symlinked target path yields false "unknown"
- **Severity:** Medium
- **Files:** `lib/detector.sh:136-148`, `lib/detector.sh:250-258`, `lib/validator.sh:100-119`
- **Evidence:** `--detect` on a symlink to a project directory returned `No stack evidence found` and `stacks: 0`; the canonical path returned `Stack: node ... high confidence (score 3)`. Symlinks *inside* a target are correctly pruned.
- **Impact:** Linked workspace paths silently appear empty, contrary to the detector's read-only evidence promise.
- **Recommended fix:** Canonicalize the accepted target root once (`cd -P "$target_root" && pwd`) for all `find` roots while preserving the display path.
- **Verification criteria:** Symlink and canonical path produce identical stack records, evidence paths and confidence.

### AEF-012 — Installed `detect-stack.sh` is a divergent legacy detector
- **Severity:** Medium
- **Files:** `framework/scripts/detect-stack.sh:5-6,17-41,44,51-55`, `config/manifest.json:30`, `profiles/core.json:31`, `framework/core/AGENTS.md:374`
- **Evidence:** Running the installed script in the repository printed `Stack evidence in .../framework` and `No application stack detected`, ignoring the CLI's `config/detection.json` signals and any target argument; it hardcodes different signals (`compose.yml`, `.github/workflows/`, `.devcontainer/`, `.agent/quality.conf`) and uses `[[ -f ]]` which follows symlinks.
- **Impact:** Two user-facing "stack evidence" commands disagree on target, signals, symlink policy and conclusions.
- **Recommended fix:** Make the script a thin wrapper over `bin/agentic-init --detect "$ROOT"` (or source `lib/detector.sh`), or remove it from manifests and docs.
- **Verification criteria:** Both interfaces emit the same stack IDs/evidence for the same target; no hardcoded competing signal list remains.

### AEF-013 — Stale/contradictory public documentation
- **Severity:** Medium
- **Files:** `docs/RELEASE_READINESS.md:10`, `docs/ARCHITECTURE.md:34`, `docs/ENVIRONMENT.md:6`, `framework/docs/KNOWN_ISSUES.md:16`, `framework/docs/CHANGELOG.md:53`, `docs/PROFILES.md:8-10`, `profiles/core.json:44-51`, `profiles/enterprise.json:90`, `framework/docs/CLI_REFERENCE.md:19-30,156`
- **Evidence:** Runner registers **23** suites (`tests/run-tests.sh:9-33`) and the isolated run produced **719** asserted passes; docs still say "22 suites, 719 assertions". `docs/PROFILES.md:8` says core has "the two portable specialist bodies" but `profiles/core.json:44-51` installs all eight bodies; line 9 calls adapters a full-only addition although bodies are already in core; line 10 omits the enterprise global agent template. The installed CLI reference omits `--list-skills` and `--activate-skills` and omits the `skills=` status count actually printed at `bin/agentic-init:335`.
- **Impact:** Users and release reviewers cannot rely on the documented evidence or profile contents.
- **Recommended fix:** Regenerate counts from the runner, correct profile descriptions, and sync the installed CLI reference with `docs/CLI.md`.
- **Verification criteria:** Automated doc assertions compare suite count/status fields/profile file counts with the code and manifests.

### AEF-014 — Hook path contradiction in installed instructions
- **Severity:** Medium
- **Files:** `adapters/claude-code/CLAUDE.md:21`, `framework/docs/AGENT_WORKFLOW.md:526-527`, `lib/hooks.sh:14-23`, `docs/PROFILES.md:33`
- **Evidence:** Generated instructions say hooks live in `.agent/hooks/pre-commit` / `.agent/hooks/pre-push`, but the installer resolves hooks via `git -C "$target" rev-parse --git-path hooks` (typically `.git/hooks`) and `docs/PROFILES.md:33` explicitly says no separate hooks directory is needed.
- **Impact:** Users may edit or audit the wrong hook path and believe quality gates are wired when they are not.
- **Recommended fix:** Replace `.agent/hooks/` references with "Git hooks path (`git rev-parse --git-path hooks`)" in adapter and workflow docs.
- **Verification criteria:** No installed file references `.agent/hooks`; a probe asserts hook files exist at the Git path after install.

### AEF-015 — `--skills` with `minimal` records phantom declarations
- **Severity:** Medium
- **Files:** `lib/installer.sh:102-106`, `lib/installer.sh:642-650`, `profiles/minimal.json:7-13`
- **Evidence:** `agentic-init <target> --profile minimal --skills debugging` exited 0 with manifest `[{"id":"debugging","enabled":true}]` but `find .agents/skills -name SKILL.md` returned 0 files.
- **Impact:** `--status` reports a skill that was never installed; skill inventories and future updates are inconsistent.
- **Recommended fix:** Only record skills whose SKILL.md entries survived the profile filter, or reject `--skills` when the selected profile has no skill entries.
- **Verification criteria:** Manifest skill count equals the number of installed SKILL.md files for every profile/skill combination.

### AEF-016 — Test suite has hard-coded registration and false-positive patterns
- **Severity:** Medium
- **Files:** `tests/run-tests.sh:9-33`, `tests/test-lib.sh:83-100`, `tests/installer/p3-install.sh:25-32`, `tests/installer/p8-existing-files.sh:22-25`, `tests/updater/p7-update.sh:25-32`, `tests/detector/p4-detect.sh:19-21`, `tests/profiles/p8-switches.sh:19-21`, `tests/installer/p3-structure.sh:36-38`, `tests/detector/p4-structure.sh:34-46`, `tests/skills/skills-funnel.sh:34-45,56-61`
- **Evidence:** New test files are not auto-discovered. `file_lacks()` passes when the file is absent. Several "no write" snapshots list filenames via `find` only, not content hashes. `grep -c ... > 0` proves only that at least one entry string exists. The skills suite asserts 6 of the 9 registered IDs and never exercises interactive `[E/D/S/Q]` choices (`tests/skills/skills-funnel.sh:122-133` covers only the non-TTY fallback). No test covers unwritable targets, modified hooks without `--force`, hard conflicts during install, or installed manifest validation during install.
- **Impact:** The 719-assertion gate can pass despite missing coverage; the AEF-001 defect passed the suite.
- **Recommended fix:** Auto-discover suites; replace filename snapshots with content hashes; make `file_lacks` fail on missing files; add the missing scenarios listed above; add pty-based funnel tests.
- **Verification criteria:** Removing a critical assertion causes a suite failure; every registered skill ID is asserted; interactive disable is covered.

### AEF-017 — Cross-platform claims are unverified; Bash 3.2 exposure
- **Severity:** Medium
- **Files:** `lib/manifest.sh:121,130`, `tests/structure/p1-structure.sh:104-106`, `tests/updater/p8-lifecycle.sh:80-89`, `tests/skills/skills-funnel.sh:34-45,70,90,100`, `docs/RELEASE_READINESS.md:21`
- **Evidence:** `set -uo pipefail` plus empty-array expansions (`"${AI_MANIFEST_INTEGRATIONS[@]}"`) are unsafe on Bash 3.2 (macOS default). Tests use GNU-style `grep --exclude-dir`, a hardcoded `/bin/cp` shim, and `eval`-built commands with inconsistently quoted temp paths. Release docs admit macOS/WSL/Windows were not run; only Bash 5.3.9 Linux was exercised in this audit.
- **Impact:** Claims of portability are unsupported; empty-profile installs or tests may fail on older Bash; paths with spaces/metacharacters can break `eval`-based tests.
- **Recommended fix:** Guard empty-array expansions, replace GNU-only flags with portable equivalents, remove `eval`, parameterize `cp`, and run CI on macOS/BSD userlands before claiming support.
- **Verification criteria:** Full suite passes on Bash 3.2 and a BSD/macOS host; minimal-env run remains green.

### AEF-018 — Integration advisories emitted without opt-in contradict docs
- **Severity:** Medium
- **Files:** `docs/CLI.md:59,63`, `lib/skills.sh:99-104`, `lib/installer.sh:665-669`
- **Evidence:** `docs/CLI.md:59` says "The advisory note is written only to `.agentic/INTEGRATIONS.md`." But every install that selects skills writes `SKILLS.md` containing `## Contextual External Integration Suggestions` with `Manual install:` commands sourced from `config/integrations.json`, without any `--with` opt-in.
- **Impact:** External-tool suggestions appear in a second advisory file; the documented opt-in boundary is unclear.
- **Recommended fix:** Either move suggestions behind an explicit opt-in or correct the documentation to describe both advisory files.
- **Verification criteria:** With no `--with`, no external manual commands appear in generated files (or docs explicitly say they do), and corresponding tests assert the chosen contract.

---

## 6. Low Priority Findings

### AEF-019 — Dry-run force message can be wrong
- **Severity:** Low
- **Files:** `bin/agentic-init:419-423`
- **Evidence:** When `--dry-run --force` is used, the code still warns `conflicts detected; install would exit 5 without --force` for remaining conflicts; hard conflicts are not bypassable by `--force`, so the wording is misleading.
- **Impact:** Users may believe `--force` would resolve a hard conflict.
- **Recommended fix:** Distinguish soft from hard conflicts in the warning.
- **Verification criteria:** Dry-run with a hard conflict states that `--force` cannot bypass it.

### AEF-020 — Workspace confidence overstates weak evidence
- **Severity:** Low
- **Files:** `lib/detector.sh:311-314`, `lib/detector.sh:334-355`
- **Evidence:** A fixture with only `tools/Dockerfile` (infra score 2) and `tools/Makefile` (scripts score 1) produced `Workspace: tools - high confidence (score 3)`, while root stacks were `medium` and `low`. Root/layout confidence uses the maximum single rule score; workspace confidence uses the sum.
- **Impact:** Inconsistent confidence semantics can overstate weak evidence.
- **Recommended fix:** Derive workspace confidence from the maximum rule score, or document the aggregate rule explicitly.
- **Verification criteria:** Aggregated weak signals do not outrank the documented confidence thresholds unexpectedly.

### AEF-021 — Detection depth limit undocumented
- **Severity:** Low
- **Files:** `lib/detector.sh:7-9,249-258,288-297`, `docs/CLI.md:51-53`
- **Evidence:** Default `AI_DETECT_MAX_DEPTH=4`. A fixture with `a/b/c/d/e/package.json` produced `No stack evidence found`; with `AI_DETECT_MAX_DEPTH=5` it produced a high-confidence workspace. No CLI doc/help text mentions the limit.
- **Impact:** Deep monorepos appear empty with no hint that a cap applied.
- **Recommended fix:** Add a documented `--detect-depth N` flag or document the env var in help/docs and emit a truncation notice.
- **Verification criteria:** Help text mentions the limit; a deep fixture explains why evidence was skipped.

### AEF-022 — OpenCode README understates architect permissions
- **Severity:** Low
- **Files:** `adapters/opencode/README.md:23`, `adapters/opencode/agents/architect.md:18-35`
- **Evidence:** README says architect has "No edits, no shell; read/search tools only", but the agent's permission rules allow six specific read-oriented shell patterns (`git diff*`, `git status*`, `git log*`, `git show*`, `rg *`, `ls *`) after a broad shell deny.
- **Impact:** Reviewers may misjudge the specialist's blast radius.
- **Recommended fix:** Change the table to "no edits; read-only shell allowlist".
- **Verification criteria:** Documentation matches the exact permission rules generated for every specialist.

### AEF-023 — Inert profile metadata and duplicated installed agent bodies
- **Severity:** Low
- **Files:** `profiles/full.json:6`, `profiles/enterprise.json:6`, `lib/profiles.sh:61-176`, `config/manifest.json:43-50`
- **Evidence:** Profile `adapters` arrays list adapter names but `lib/profiles.sh` reads only `entries`; adapter installation is driven by inventory entries. Core/full/enterprise also install eight canonical agent bodies into the target at `framework/agents/*.md`, while generated adapters contain expanded copies of the same text.
- **Impact:** Two sources of truth for "which adapters are installed" and duplicated installed prose increase drift risk.
- **Recommended fix:** Have profile validation consume the `adapters` metadata or remove it; document why canonical bodies are installed or drop them from installed sets.
- **Verification criteria:** Metadata changes alter behavior or are removed; installed tree contains no unused duplicate bodies.

### AEF-024 — Minor documentation/test hygiene gaps
- **Severity:** Low
- **Files:** `bin/agentic-init:146-157`, `docs/CLI.md:9-19`, `lib/skills.sh:53-64`, `docs/CLI.md:15,63`, `tests/profiles/p5-profiles.sh:43`
- **Evidence:** `--help`/`--version` short-circuit later flags (documented only in `framework/docs/CLI_REFERENCE.md:15`); `--list-skills` claims "activation conditions" but `ai_list_skills` prints only label, description and category; `tests/profiles/p5-profiles.sh:43` passes the real repository as a `--dry-run` target expecting an early usage error.
- **Impact:** Small expectation mismatches; one test would touch the real repo if flag-ordering regressed.
- **Recommended fix:** Document short-circuiting, print actual activation conditions or remove the claim, and use a temp fixture in the profile test.
- **Verification criteria:** Docs and output agree; no test passes a real repository path to a mutating action.

---

## 7. Security Findings

### Verified controls (no finding)
- **Path traversal:** A modified isolated copy with `../../escaped-TASKS.md` in `profiles/minimal.json` exited 6 with `unsafe profile path in minimal ...`; no escape file was created; `--check` also exited 6.
- **Backup containment and integrity:** `lib/backup.sh:51-134` rejects symlinks and out-of-root backup directories and verifies SHA-256. Forced replacement produced a backup whose content and hash matched the original user file.
- **Symlink execution safety:** Hooks that are symlinks are skipped (`lib/hooks.sh:70-73`, `154-159`); backup and removal paths reject symlink components.
- **Declaration-only integrations:** No download/install/execute path exists for `--with`; tests use shims to confirm no tool execution.

### Residual security-relevant risks
- AEF-003 (no signal-safe rollback), AEF-007 (mutating funnel without preflight), AEF-008 (plan/apply mismatch), AEF-014 (misleading hook path), AEF-017 (untested platforms), AEF-024 (real-repo path used in one test). None was observed to cause data loss or unauthorized writes in this audit, but they weaken the safety contract.
- Claude subagents rely on `permissionMode: plan` and instruction-level read-only rules while OpenCode/Kilo use explicit permission maps (`adapters/claude-code/agents/*.md` vs `adapters/opencode/agents/*.md`, `adapters/kilo-code/agents/*.md`). Enforcement in live Claude/Kilo sessions remains a manual target-environment check, as `docs/RELEASE_READINESS.md:24` already acknowledges.

---

## 8. Test Results

### 8.1 Suite execution (isolated copy only)
- Copy: `/tmp/opencode/audit-20261127/repo` (created with `cp -a` from the audited repository; `.git` excluded from checksum comparison only).
- Command: `bash tests/run-tests.sh` from the copy.
- Result: **exit 0; 23 suites run; 0 failed**. Sum of each suite's `Passed:` line = **719 asserted passes**, 0 failures. This matches the assertion count in the docs but not the documented suite count (22).
- Minimal environment: `env -i PATH=/usr/bin:/bin HOME=/tmp LC_ALL=C LANG=C bash tests/run-tests.sh` → **exit 0; 23 suites; 719 passed; 0 failed**.
- Real repository `git status --porcelain` remained empty after all probes. No destructive command was run against the working repository.

### 8.2 Representative empirical probes (all under `/tmp/opencode/audit-20261127`)

| Probe | Command/action | Observed result |
| --- | --- | --- |
| Profiles | `agentic-init <target> --profile {minimal,core,full,enterprise}` | exit 0 for all; manifest file counts 5/44/80/83; skills 0/9/9/9; no duplicate destinations |
| Upgrade/downgrade | minimal → `--update --profile full` → `--update --profile minimal` | counts 5 → 80 → 5; dry-run listed `ORPHAN_REMOVE`; no unexpected leftovers outside the five minimal destinations |
| Skill selection | `--skills backend-api,code-review`; update to `--skills debugging` | initial 2 skill files, then only `debugging/SKILL.md`; manifest tracked the change |
| Minimal + skills | `--profile minimal --skills debugging` | exit 0; manifest recorded `debugging`, 0 skill files installed (AEF-015) |
| Interactive funnel | TTY session choosing `d` for `backend-api` | transcript `→ disabled`; `SKILLS.md` still `Enabled: true`; manifest unchanged (AEF-001) |
| Existing user file | install with `docs/TASKS.md` already present | exit 5; user file unchanged; only 1 file present |
| Forced backup | same target with `--force` | exit 0; backup content/hash matched `MY OWN TASKS`; managed block installed |
| Modified owned file | append text, then `--remove` / `--remove --force` | exit 5 then exit 0; file removed only with force; uninstall backup retained original |
| Managed block | prefix line added to `AGENTS.md`, then `--update` | exit 0; prefix preserved; one managed block remained |
| Repeat install | second identical install | exit 0; SHA-256 of all non-backup files identical before/after |
| Symlinked parent | `docs` symlink, destination absent, dry-run vs real | dry-run exit 0 with 5 CREATEs; real exit 1 `symlink in destination path: docs` + rollback (AEF-008) |
| Malicious manifest | `../../escaped-TASKS.md` in isolated copy | install exit 6, `--check` exit 6, no escape file created |
| SIGKILL during staging | kill on 6th `cp` | exit 137; 0 target files; no manifest |
| SIGKILL during apply | kill on 95th `cp` | exit 137; 22 target files; no manifest/backup; `--status` said not installed; retry exited 0 (AEF-003) |
| Uninstall leftovers | core install with skills + integration, then `--remove` | exit 0; `.agentic/SKILLS.md` remained; status warned "exists without a readable manifest" (AEF-009) |

### 8.3 Test-quality limitations
See AEF-016 and AEF-017. Notably, no automated test covers the interactive disable path that failed in AEF-001, the requested framework detectors (AEF-004), or SIGKILL recovery (AEF-003).

---

## 9. Missing Features

1. Persistent per-skill `enabled` state end-to-end (funnel → `SKILLS.md` → manifest → update).
2. Native `@AGENTS.md` import in the Claude Code adapter.
3. Signal-safe installation with an explicit interrupted state and recovery procedure.
4. Detection rules for Next.js, React, Django, DRF, FastAPI, Express, PostgreSQL and Redis.
5. Spec-compliant skill `name` metadata with automated validation.
6. Auto-discovery of test suites and content-aware no-write assertions.
7. Documented/configurable detection depth for deep monorepos.
8. Uninstall cleanup (or explicit documented retention) for `.agentic/SKILLS.md`.
9. Plan-time rejection of symlinked parent directories so dry-run matches apply.
10. Consistent activation-condition reporting from `--list-skills`.

---

## 10. Recommended Remediation Plan

### Phase 0 — Blockers (before any release)
1. **AEF-001:** implement and test persistent skill enable/disable; remove misleading "next update persists it" text.
2. **AEF-002:** add `@AGENTS.md` import to `adapters/claude-code/CLAUDE.md`.
3. **AEF-003:** add signal handlers/journaling plus an explicit recovery procedure and kill-point tests.
4. **AEF-004:** add the eight requested detection rules and exact-ID fixtures.
5. **AEF-005:** normalize all skill `name:` values and enforce the rule in `validate-docs.sh`.

### Phase 1 — Safety and truthfulness
6. **AEF-006/AEF-007:** fix the inspection-modifier guard and target preflight for `--activate-skills`.
7. **AEF-008/AEF-009:** align dry-run with apply for symlinked parents; clean up or document `SKILLS.md` on uninstall.
8. **AEF-010/AEF-011/AEF-012:** fix detector marker parsing, target canonicalization, and the divergent installed detector.
9. **AEF-013/AEF-014/AEF-018:** regenerate docs from code/manifests and correct hook/advisory descriptions.
10. **AEF-015:** prevent phantom skill declarations.

### Phase 2 — Test and platform hardening
11. **AEF-016:** auto-discover suites; remove false-positive assertion patterns; add interactive funnel and missing failure-path tests.
12. **AEF-017:** make empty-array expansions and test helpers Bash 3.2-safe; run CI on macOS/BSD before claiming portability.
13. **AEF-019–AEF-024:** resolve low-priority wording, confidence and metadata inconsistencies.

**Exit criteria for a release candidate:** all Phase 0 and Phase 1 items closed with regressions; full suite and minimal-env suite green; at least one non-Linux platform run recorded; release docs regenerated from actual suite output; independent re-audit of the changed paths.

---

## 11. Release Readiness Assessment

**Verdict: NOT READY for production release.**

Evidence supporting the verdict:

- An advertised core feature (skill activation funnel) does not persist disable decisions and reports the wrong state (AEF-001).
- The Claude Code adapter can prevent the canonical engineering contract from loading by default (AEF-002).
- Interrupted installs demonstrably leave files without installation state (AEF-003).
- The detector cannot identify eight explicitly requested frameworks/datastores (AEF-004).
- All installed skills violate a portable metadata specification (AEF-005).
- Public release docs describe 22 suites while the runner executes 23, and profile descriptions disagree with manifests (AEF-013).
- Portability claims remain unverified outside Linux/Bash 5 (AEF-017).

Positive evidence prevents a harsher verdict: conflict gates, backup hashing, managed-block preservation, path traversal prevention and profile validation all behaved correctly in empirical probes, and 719 assertions pass in both normal and minimal environments. The project is a plausible release candidate **after** Phase 0 and Phase 1 remediation and a independent re-verification; it should not be labeled production-ready on the current evidence.

---

*End of report. No source code, configuration, tests or existing documentation were modified during this audit.*
