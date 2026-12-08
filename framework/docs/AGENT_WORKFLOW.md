# Agentic AI Software Engineering Workflow

> **Status:** Adopted framework. Project-specific content is still `TBD`.
> **Normative contract:** [`../AGENTS.md`](../AGENTS.md). If this document and `AGENTS.md` conflict, `AGENTS.md` wins and the conflict must be fixed.
> **Current facts:** [`PROJECT_PROFILE.md`](PROJECT_PROFILE.md).
> **Backlog:** [`TASKS.md`](TASKS.md).

This document describes how AI agents and humans build {{PROJECT_NAME}} from discovery to production. The goal is not to maximize the number of agents. The goal is to maximize **context quality, task clarity, verification strength, and human control over risk**.

---

## 1. Operating Principles

1. **Context before code.** An agent that has not loaded the right context is not ready to edit.
2. **One atomic task.** Small, testable changes beat large, ambiguous ones.
3. **Contracts before parallel work.** API, schema, and component contracts are agreed before frontend and backend work split.
4. **Deterministic verification over persuasion.** Tests, lint, type checks, builds, and CI enforce quality; prompts only guide.
5. **Evidence over claims.** A task is complete only when the acceptance criteria and verification checks pass.
6. **Human control over irreversible risk.** Routine low-risk work is autonomous; architecture, dependencies, destructive data changes, security policy, and production actions require approval.
7. **One source of truth.** Rules live in `AGENTS.md`; product scope in `PRD.md`; decisions in `ADR.md`; execution in `TASKS.md`.
8. **Continuous feedback.** Every phase updates the context for the next phase.

---

## 2. Lifecycle Overview

```text
01 Project Discovery
   Requirements · Research · Feasibility · Scope
        ↓
02 Context Engineering
   PRD · ADR · Architecture · Schema · API · UI/UX · Tasks
        ↓
03 AI Planning
   Task breakdown · Dependencies · Risk · Execution plan
        ↓
04 Agentic Execution
   Implement · Refactor · Integrate · Document
        ↓
05 Automated Verification
   Tests · Lint · Type check · Build · Security · Migration
        ↓
06 Independent Review
   Code review · QA · Architecture audit · Bug fix
        ↓
07 Release and Maintenance
   CI/CD · Deployment · Monitoring · Documentation
        ↓
   Continuous feedback into context and tasks
```

### Phase 1 — Project Discovery

**Question:** What problem are we solving, for whom, and under what constraints?

Outputs:

- Problem statement, users, jobs to be done, scope, out-of-scope, assumptions.
- Feasibility notes and research findings.
- Success metrics and non-functional requirements.
- Open questions with owners.

Rules:

- Do not invent requirements.
- Mark unknown information `TBD`.
- Do not select a stack before the requirements and constraints are understood.

### Phase 2 — Context Engineering

**Question:** What must an agent know to make correct decisions without re-learning the project?

Outputs:

- `PRD.md`, `ADR.md`, `SYSTEM_ARCHITECTURE.md`, `SCHEMA_API.md`, `UI_UX.md`.
- `TASKS.md` with dependencies and acceptance criteria.
- `PROJECT_PROFILE.md` with commands, environments, and gate status.

### Phase 3 — AI Planning

**Question:** What is the smallest sequence of verifiable changes that delivers the outcome?

Outputs:

- Atomic tasks with IDs, dependencies, affected modules, acceptance criteria, and verification.
- Risk classification and approval requirements.
- Parallelization plan with explicit file ownership and contracts.

### Phase 4 — Agentic Execution

**Question:** Can the change be implemented inside the approved scope without collateral damage?

Rules:

- Inspect existing code and tests first.
- Follow existing conventions.
- Do not refactor unrelated code.
- Do not change architecture or dependencies without approval.
- Keep the diff reviewable.

### Phase 5 — Automated Verification

**Question:** What evidence proves the change works and did not break existing behavior?

Required checks, as applicable:

- Formatting, lint, type checks, unit/integration/E2E tests, build.
- Migration consistency and rollback.
- Security scan and dependency audit.
- Accessibility and performance checks.
- Manual verification for behavior that cannot be automated.

### Phase 6 — Independent Review

**Question:** What would a skeptical reviewer find?

Review dimensions:

- Correctness and edge cases.
- Regression risk.
- Security and privacy.
- Test quality and coverage.
- Architecture and maintainability.
- Performance and operability.
- Documentation accuracy.

The reviewer is read-only. Findings are prioritized by severity and include file/line references. The main agent fixes or explicitly accepts each finding.

### Phase 7 — Release and Maintenance

**Question:** Can this be deployed, observed, and rolled back safely?

Outputs:

- Versioned release and changelog.
- Verified build artifact.
- Migration and rollback plan.
- Deployment approval.
- Post-deploy health checks and monitoring.
- Updated runbook, known issues, and handoff.

---

## 3. Context Engineering

Context is the agent's working memory. It has three layers.

### Layer 1 — Global Instructions

Location examples:

- `~/.config/opencode/AGENTS.md`
- `~/.claude/CLAUDE.md`

Contains personal, cross-project preferences:

- Communication style and language.
- General coding preferences.
- Safety and approval defaults.
- Preferred tools and workflow habits.

Do not put project-specific architecture or secrets here. A portable template is provided at `templates/global-AGENTS.md`.

### Layer 2 — Project Instructions

Location:

- `AGENTS.md` (canonical)
- `CLAUDE.md` (thin adapter)
- `opencode.json` and tool-specific settings

Contains:

- Project state and constraints.
- Architecture and tech-stack rules.
- Commands and verification.
- File modification and dependency policies.
- Approval matrix.
- Documentation maintenance rules.

### Layer 3 — Task-Specific Context

Location:

- Relevant sections of `docs/`
- The selected task in `TASKS.md`
- Implementation plans in `.agent/plans/`
- Skills in `.agents/skills/`
- Source code, tests, schemas, and configs

Contains only what the current task needs: acceptance criteria, contracts, UI references, affected modules, and verification commands.

### Context Loading Protocol

1. Load the core context: `PROJECT_PROFILE`, `TASKS`, `HANDOFF`.
2. Select the task.
3. Use the router in `AGENTS.md` to load task-specific documents.
4. Read the relevant source files and tests.
5. State assumptions and gaps before planning.
6. Do not load the entire repository by default.

### Context Budget Rules

- Prefer section-level reading over whole-document reading.
- Do not paste full PRDs, schemas, or logs into prompts.
- Summarize long evidence; keep raw logs in `.agent/reports/` when needed.
- If context exceeds what the task needs, narrow the task or split it.
- If two sources disagree, stop and resolve the conflict.

### Context Anti-Patterns

- Loading every document "just in case."
- Relying on conversational memory instead of files.
- Copying rules into multiple files.
- Treating a stale document as current truth.
- Hiding uncertainty behind confident prose.

---

## 4. Documentation System

| File | Responsibility |
| --- | --- |
| `AGENTS.md` | Enforceable rules, approval matrix, context router |
| `README.md` | Human entry point and repository map |
| `CLAUDE.md` | Thin Claude Code pointer to `AGENTS.md`; generated subagents live in `.claude/agents/` |
| `docs/AGENT_WORKFLOW.md` | Detailed lifecycle, roles, protocols, automation |
| `docs/PROMPTS.md` | Reusable entry prompts for sessions, review, audit, and release |
| `docs/PROJECT_PROFILE.md` | Current stack, commands, environments, owners |
| `docs/PRD.md` | What is being built, for whom, and why |
| `docs/ADR.md` | Why architecture and technology choices were made |
| `docs/SYSTEM_ARCHITECTURE.md` | How the system is structured and how data flows |
| `docs/SCHEMA_API.md` | Database and API contract |
| `docs/UI_UX.md` | Design system, responsive behavior, accessibility |
| `docs/TASKS.md` | Execution backlog, task states, evidence |
| `docs/TESTING.md` | How correctness is verified |
| `docs/SECURITY.md` | How security and privacy are protected |
| `docs/DEPLOYMENT.md` | How software reaches production and rolls back |
| `docs/CHANGELOG.md` | What changed |
| `docs/KNOWN_ISSUES.md` | Known bugs, limitations, technical debt |
| `docs/GLOSSARY.md` | Shared domain and engineering language |

### Documentation Rules

- Documentation is part of the deliverable.
- Update the source of truth, not a copy.
- Record decisions and evidence, not only outcomes.
- Remove `TBD` markers when decisions are made.
- Do not create documents the project does not need. Use the minimum set from `docs/README.md`.

---

## 5. Agent Roles and Delegation

| Role | Responsibility | Default permissions | Typical output |
| --- | --- | --- | --- |
| Project Architect | PRD, ADR, architecture, technical decisions | Read-only + planning | Architecture review, ADR draft, risk analysis |
| Research Agent | Documentation, libraries, APIs, feasibility | Read-only + web | Research brief with sources and recommendation |
| Backend Engineer | Data model, API, auth, business logic | Write within task scope | Implementation + tests + contract update |
| Frontend Engineer | UI, state, accessibility, responsive behavior | Write within task scope | Components + tests + UI documentation |
| QA Engineer | Test strategy, execution, regression analysis | Read-only + test execution | Verification report and failure analysis |
| Security Auditor | Threat model, OWASP, permissions, secrets | Read-only + scanners | Findings by severity with remediation |
| Code Reviewer | Correctness, maintainability, architecture, tests | Read-only | Review findings with file/line references |
| DevOps Engineer | CI/CD, deployment, observability, rollback | Read-only unless authorized | Pipeline review, runbook, release checklist |

### Active Agent Set

Start with:

1. **Main agent** — orchestrates and implements.
2. **Reviewer** — independent read-only review.
3. **QA Engineer** — verification and failure analysis.
4. **Security Auditor** — security-sensitive changes.

Add `architect`, `researcher`, and `devops-engineer` when the task needs them. Backend and frontend specialization can initially live as skills rather than separate writing agents.

### Delegation Rules

- The main agent decomposes the task, defines acceptance criteria, and owns integration.
- A specialist receives only the context needed for its review.
- Read-only specialists do not edit files.
- A specialist that needs a fix reports the finding; the main agent applies it.
- Write agents require separate worktrees and disjoint file ownership.
- No agent may change architecture, dependencies, schema, security policy, or production configuration without approval.
- Subagents must not spawn further subagents unless explicitly allowed.
- Conflicting findings are resolved by evidence and recorded in the task or ADR.

### Example: Authentication Feature

1. **Architect** reviews the authentication flow and records the decision.
2. **Backend Engineer** implements the model, serializer, endpoints, and tests.
3. **Frontend Engineer** implements login, registration, and protected routes against the agreed contract.
4. **QA Engineer** verifies success, failure, duplicate, invalid-input, and session-expiry cases.
5. **Security Auditor** reviews token handling, password storage, permissions, rate limiting, and secrets.
6. **Reviewer** checks the integrated diff for correctness and regressions.
7. **Main Agent** resolves findings, runs the full gate, updates documentation, and reports.

Do not run backend and frontend implementation in parallel before the API contract is agreed.

---

## 6. Task Management

`TASKS.md` is a mini project-management system, not a checklist.

### Required Task Fields

- Unique task ID (`AREA-001`).
- Title.
- Status.
- Priority (`P0`–`P3`).
- Phase.
- Owner.
- Dependencies.
- Affected modules/files.
- Implementation steps.
- Acceptance criteria.
- Verification requirements.
- Notes, risks, and evidence.

### Task States

```text
BACKLOG → READY → IN PROGRESS → IN REVIEW → VERIFIED
                         ↑            │
                         └────────────┘
Any state → BLOCKED
```

### Definition of Ready

A task is `READY` only when:

- The outcome and scope are clear.
- Acceptance criteria are testable.
- Dependencies are resolved or explicitly available.
- Required context and access exist.
- The affected modules are known.
- Risks and approval needs are identified.

### Definition of Done

A task is `VERIFIED` only when:

- Acceptance criteria are met.
- Required checks pass, or gaps are explicitly reported.
- No known regression exists.
- Documentation and task evidence are updated.
- The diff is reviewed.
- The handoff states what remains.

### Work-in-Progress Rules

- One atomic task per writer agent.
- Do not start a new task while a `P0` task is blocked without recording why.
- If a task grows beyond its original scope, split it and record the new task.
- A task that fails verification returns to `IN PROGRESS`, not `VERIFIED`.

See [`TASKS.md`](TASKS.md) for the schema, template, and current backlog.

---

## 7. Execution Loop

```text
Context Loading
   → Impact Analysis
   → Implementation Plan
   → Approval Gate
   → Implementation
   → Self-Verification
   → Independent Review
   → Documentation Update
   → Git Checkpoint
   → Handoff
```

### 1. Context Loading

Read the core context and the task-specific documents. Inspect the relevant code and tests. Do not edit yet.

### 2. Impact Analysis

List:

- Files and modules affected.
- API, schema, and UI contract changes.
- Data migration and compatibility impact.
- Security and privacy impact.
- Test impact and regression surface.
- Rollback approach.

### 3. Implementation Plan

Write a short plan with steps, risks, verification, and approval needs. Store larger plans in `.agent/plans/`.

### 4. Approval Gate

Use the matrix in [`../AGENTS.md`](../AGENTS.md). High-risk work stops for explicit approval; routine work proceeds.

### 5. Implementation

- Make the smallest correct change.
- Follow existing patterns.
- Keep the diff reviewable.
- Add or update tests.
- Do not touch unrelated files.

### 6. Self-Verification

Run the narrow check first, then the full gate:

```bash
bash scripts/quality-gate.sh --fast
bash scripts/quality-gate.sh --full
```

Report actual results. If a command is not configured, say so.

### 7. Independent Review

For significant changes, ask a read-only reviewer to inspect the diff. Address every finding or explicitly accept it with justification.

### 8. Documentation Update

Update `TASKS.md`, `CHANGELOG.md`, contracts, decisions, known issues, and the handoff.

### 9. Git Checkpoint

Inspect the diff, stage only task files, and commit with a conventional message when the session permits. Do not push without approval.

### 10. Handoff

Update `.agent/sessions/HANDOFF.md` so the next session does not depend on conversational memory.

---

## 8. Approval Model

The normative matrix is in [`../AGENTS.md`](../AGENTS.md) Section 7. The table
below is an example-based summary for orientation only. If the two disagree,
`AGENTS.md` wins.

| Risk level | Examples | Behavior |
| --- | --- | --- |
| Low | Read docs, run tests, lint, normal bug fix, planned feature work | Autonomous |
| Medium | Additive migration, dependency patch/minor upgrade, moderate refactor | Plan review; approval if risk is unclear |
| High | New dependency, major upgrade or removal, stack change, destructive migration, auth/security policy, CI/CD change, production action | Explicit approval required |

Approval requests must state:

- What will change.
- Why it is needed.
- Alternatives considered.
- Risks and mitigations.
- Rollback.
- Exact commands.

Silence is not approval.

---

## 9. Git and Worktree Strategy

### Branching

```text
main
 ├── feat/AUTH-001-registration-api
 ├── feat/AUTH-002-login-ui
 ├── test/AUTH-003-auth-regression
 └── docs/auth-contract
```

- `main` is stable and verified.
- Use one branch per task.
- Use conventional commit messages.
- Do not force-push shared branches.
- Do not commit unrelated user changes.

### Worktrees for Parallel Agents

```text
Main repository
  main (stable)

Worktree A — Backend Agent
  feature/auth-api

Worktree B — Frontend Agent
  feature/auth-ui

Worktree C — QA Agent
  test/auth (read-only or test-only changes)

Worktree D — Review Agent
  read-only review
```

Rules:

- One writer per worktree.
- Assign disjoint files or modules.
- Agree on the API/data contract before parallel implementation.
- Re-run verification after integration.
- The reviewer works on the integrated diff, not on a stale branch.

### Merge Protocol

1. Review the branch diff against `main`.
2. Rebase or merge deliberately; resolve conflicts with both sides understood.
3. Re-run the full quality gate on the integrated result.
4. Run independent review.
5. Merge only after verification and approval.
6. Delete the branch only after merge.

---

## 10. Automation and Quality Gates

Prompts are not enforcement. Use deterministic tooling.

| Automation | Purpose | Current implementation |
| --- | --- | --- |
| Documentation validation | Required files, links, task schema, skills, agents | `scripts/validate-docs.sh` |
| Pre-commit hook | Fast checks before commit | `$(git rev-parse --git-path hooks)/pre-commit` |
| Pre-push hook | Full checks before push | `$(git rev-parse --git-path hooks)/pre-push` |
| CI documentation gate | Validate docs on push/PR | `.github/workflows/docs-validation.yml` |
| CI quality gate | Run configured checks on PR | `.github/workflows/quality-gates.yml` |
| Dependency updates | GitHub Actions updates | `.github/dependabot.yml` |
| Formatting/lint/type/test/build | Stack-specific checks | Configured in `.agent/quality.conf` |
| Migration check | Detect missing or inconsistent migrations | Configured in `.agent/quality.conf` |
| Security scan | Dependency and vulnerability scan | Configured in `.agent/quality.conf` |

### Bootstrap Behavior

The repository has no stack yet, so stack-specific commands are empty. The quality gate:

- Always validates documentation.
- Skips unconfigured checks with a clear `SKIP` message.
- Does not pretend a skipped check passed.
- Returns `INCOMPLETE` (exit 2) for `--fast`/`--full`/`--ci` when no application check is configured.
- Returns `PASS (documentation only)` only for the explicit `--docs-only` waiver.

### After Stack Selection

1. Add the real commands to `.agent/quality.conf`.
2. Update `PROJECT_PROFILE.md`.
3. Add the language/runtime setup to CI workflows.
4. Switch hooks and CI from `--docs-only` to `--fast`/`--full`/`--ci`.
5. Run the full gate until it reports `PASS`.
6. Update `DEPLOYMENT.md` and `TESTING.md`.

---

## 11. Skills Catalog

Reusable procedures live in `.agents/skills/`:

| Skill | Use when |
| --- | --- |
| `project-audit` | Onboarding to a repository or performing a read-only engineering audit |
| `feature-development` | Delivering a feature end-to-end |
| `backend-api` | Designing or changing a backend endpoint or data flow |
| `frontend-development` | Building or changing UI components and pages |
| `database-migration` | Changing the schema or migrating data |
| `debugging` | Investigating a defect or failing test |
| `code-review` | Reviewing a diff before integration |
| `security-audit` | Auditing auth, permissions, secrets, or vulnerable surfaces |
| `release-check` | Preparing and verifying a release |

Each skill contains:

1. Activation conditions.
2. Required reading.
3. Workflow steps.
4. Constraints.
5. Verification criteria.
6. Output format.

OpenCode auto-discovers `.agents/skills/`. Claude Code and other agents can read the same `SKILL.md` files manually. Do not duplicate skill content into tool-specific files.

---

## 12. Session Handoff

At the end of each session, update `.agent/sessions/HANDOFF.md` with:

- Objective.
- Completed work.
- Pending work.
- Important decisions.
- Verification evidence.
- Risks and blockers.
- Files changed.
- Next recommended task.
- Notes for the next agent.

Rules:

- Write facts, not intentions.
- Include commands and actual results.
- Do not include secrets or personal data.
- Archive previous handoffs when starting a new session (`scripts/new-session.sh`).
- The next agent must be able to continue from the file alone.

---

## 13. Daily Workflow

| Stage | Action |
| --- | --- |
| Session start | Check Git state, load core context, read handoff |
| Planning | Select one `READY` task, check dependencies, confirm acceptance criteria |
| Execution | Implement the smallest correct change |
| Verification | Run fast checks, then the full gate |
| Review | Request independent review for significant changes |
| Documentation | Update task, changelog, docs, and handoff |
| Session end | Record evidence, pending work, and next task |

Reusable entry prompts for these stages are in [`PROMPTS.md`](PROMPTS.md).

---

## 14. Tool Compatibility

| Tool | Configuration | Compatibility notes |
| --- | --- | --- |
| OpenCode | `AGENTS.md`, `opencode.json`, `.opencode/agents/`, `.agents/skills/` | Auto-loads project rules; discovers skills and generated specialist adapters; supports permission guardrails |
| Claude Code | `CLAUDE.md`, `.claude/agents/`, `.agent/` scripts, `.agents/skills/` | `CLAUDE.md` points to `AGENTS.md`; generated subagents use read-only, plan-mode tools; skills are loaded manually |
| Kilo Code | `AGENTS.md`, `.kilo/agents/` | Generated subagents use `description`, `mode: subagent`, and deny-by-default permissions; canonical rules stay in `AGENTS.md` |
| Other agents | `AGENTS.md` | Follow the workflow and approval matrix |

**Compatibility rules:**

- `docs/` is the common source of truth.
- `AGENTS.md` is the shared project contract.
- `CLAUDE.md` is a thin adapter, never a second rulebook.
- Tool-specific configuration is isolated and documented.
- Do not duplicate the same instruction in multiple places.
- Verify tool behavior before claiming compatibility.

---

## 15. Adoption Levels

### Level 1 — Essential

- `AGENTS.md`
- `PROJECT_PROFILE.md`
- `PRD.md`
- `ADR.md`
- `SYSTEM_ARCHITECTURE.md`
- `SCHEMA_API.md`
- `UI_UX.md`
- `TASKS.md`
- Basic testing and Git workflow

### Level 2 — Advanced

- Read-only specialist agents
- Reusable skills
- Session handoff
- Independent code review
- Automated quality gates
- Security audit
- Git worktrees

### Level 3 — Professional

- Multi-agent orchestration
- Parallel development with contracts
- Automated regression testing
- Full CI/CD pipeline
- Monitoring and observability
- Release management
- Continuous architecture audit

Do not jump to Level 3 before Level 1 is reliable.

---

## 16. Metrics and Continuous Improvement

Track what improves outcomes, not activity:

| Metric | Question |
| --- | --- |
| Task cycle time | How long from `READY` to `VERIFIED`? |
| Verification pass rate | How often does the first full gate pass? |
| Escaped defects | What reached review or production despite checks? |
| Rework rate | How often does a task return from review? |
| Context gaps | How often is a task blocked by missing documentation? |
| Review findings | What classes of defects recur? |
| Gate coverage | Which checks are configured and enforced? |
| Handoff completeness | Can the next agent continue without the previous conversation? |

Review these periodically and update the workflow, skills, or documentation. Do not add agents or ceremony without a measurable problem.

---

## 17. Anti-Patterns

- Giving one agent an entire product and expecting production quality.
- Loading all documentation for every task.
- Parallel frontend/backend work before the API contract exists.
- Treating tests as optional or "later."
- Hiding failed checks in a summary.
- Changing architecture inside a bug fix.
- Adding dependencies without approval.
- Copying rules into every tool's config.
- Letting two agents edit the same files concurrently.
- Marking a task `VERIFIED` because the code "looks right."
- Using session memory instead of a written handoff.
- Over-documenting a small MVP.
- Adding agents to compensate for weak context or weak verification.

---

## 18. New Project Bootstrap Checklist

Use this framework as a universal starting point:

1. Copy the framework skeleton (excluding project-specific content).
2. Set the project name and status in `README.md`, `AGENTS.md`, and `PROJECT_PROFILE.md`.
3. Run the project's discovery task; fill `PRD.md` and `GLOSSARY.md`.
4. Select the stack; record it in `ADR.md` and `PROJECT_PROFILE.md`.
5. Define architecture, schema/API, and UI/UX.
6. Configure `.agent/quality.conf` and CI setup steps.
7. Enable strict quality gates.
8. Initialize Git, install hooks, and create the first task branch.
9. Deliver a small vertical slice with tests.
10. Run the full gate, independent review, and release check.
11. Record the handoff and update this workflow with lessons learned.

---

## 19. References

- [`../AGENTS.md`](../AGENTS.md) — normative contract.
- [`README.md`](README.md) — documentation map.
- [`PROJECT_PROFILE.md`](PROJECT_PROFILE.md) — current facts.
- [`TASKS.md`](TASKS.md) — task system and backlog.
- [`PROMPTS.md`](PROMPTS.md) — reusable entry prompts.
- [`TESTING.md`](TESTING.md) — verification strategy.
- [`SECURITY.md`](SECURITY.md) — security policy.
- [`DEPLOYMENT.md`](DEPLOYMENT.md) — release and rollback.
- `templates/global-AGENTS.md` — Layer 1 instruction template.
