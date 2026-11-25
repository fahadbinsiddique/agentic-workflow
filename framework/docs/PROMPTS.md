# Reusable Agent Prompts

> **Status:** Active templates.
> These prompts are entry points, not a second rulebook. They reference [`../AGENTS.md`](../AGENTS.md) and [`AGENT_WORKFLOW.md`](AGENT_WORKFLOW.md); those documents remain authoritative.
>
> Replace `<TASK-ID>` and other placeholders before use. Never include secrets or personal data in a prompt.

## 1. Daily Execution Prompt

Use at the start of a working session.

```text
Act as the Lead Engineering Agent for {{PROJECT_NAME}}. Follow AGENTS.md, docs/AGENT_WORKFLOW.md, and the project's approval matrix.

Before editing:
1. Inspect Git status and preserve all uncommitted user changes.
2. Read docs/PROJECT_PROFILE.md, docs/TASKS.md, and .agent/sessions/HANDOFF.md.
3. Select <TASK-ID> if provided; otherwise select the highest-priority READY task.
4. Load only the context required by the router in AGENTS.md.
5. Analyze affected files, contracts, data, tests, and risks.
6. Present a concise implementation plan with acceptance criteria, verification commands, and rollback.

Then:
7. Wait for approval only for high-risk work. Routine work inside the approved scope may proceed.
8. Implement the smallest correct change using existing conventions.
9. Add or update tests. Do not disable or weaken checks.
10. Run `bash scripts/quality-gate.sh --fast`, then `--full` when appropriate.
11. Request independent review for significant changes.
12. Update docs/TASKS.md, docs/CHANGELOG.md, affected docs, and the handoff.
13. Report exactly what changed, what was verified, what was not verified, and the next task.

Constraints:
- One atomic task at a time.
- No unapproved stack, dependency, schema, or security-policy changes.
- No fabricated requirements or verification results.
- Never push, deploy, or perform destructive operations without approval.
```

## 2. Initialization Prompt for a New Project

Use only when bootstrapping a new repository. Do not run it on an already initialized project without reviewing the existing files first.

```text
Act as a Principal Software Architect, Staff Engineer, DevOps Engineer, QA Architect, and Agentic Workflow Engineer.

Your mission is to analyze this repository and establish a production-grade agentic software engineering environment. Do not implement application features during initialization.

PHASE 1 — DISCOVERY
1. Inspect the repository structure, stack, dependencies, configuration, models, APIs, UI, tests, and existing documentation.
2. Identify existing agent instructions and tool-specific configuration.
3. Detect incomplete work, security risks, and technical debt.
4. Never assume the project is new. Never overwrite working implementations or uncommitted user changes.

PHASE 2 — CONTEXT
Create or improve the documentation in docs/:
- PRD, ADR, SYSTEM_ARCHITECTURE, SCHEMA_API, UI_UX, TASKS, TESTING, SECURITY, DEPLOYMENT, CHANGELOG, KNOWN_ISSUES, GLOSSARY, PROJECT_PROFILE, AGENT_WORKFLOW.
Mark unknown product or technical facts as TBD. Do not invent requirements.

PHASE 3 — CONTROL PLANE
Create or update AGENTS.md as the canonical contract. Include mandatory context loading, stack constraints, coding standards, file and dependency policies, migration rules, security requirements, testing and verification, Git/worktree rules, documentation maintenance, delegation, error recovery, and approval requirements.
Create thin tool adapters only where needed. Do not duplicate rules.

PHASE 4 — AGENTS AND SKILLS
Define specialist roles and reusable skills with activation conditions, required reading, workflow, constraints, and verification. Prefer read-only permissions for research and review.

PHASE 5 — TASKS AND AUTOMATION
Create atomic tasks with IDs, dependencies, acceptance criteria, verification, and evidence.
Configure deterministic quality gates where possible: formatting, lint, tests, build, migration checks, security scans, hooks, and CI.
Do not introduce unnecessary dependencies.

PHASE 6 — VALIDATION
Verify documentation consistency, links, referenced paths, task schema, skills, agents, JSON/YAML, shell syntax, and applicable checks.
Report:
- Existing project analysis
- Files created or updated
- Agent architecture
- Automation configuration
- Outstanding decisions
- Validation results
- Recommended next steps

Stop and ask when requirements or high-risk decisions are unclear.
```

## 3. Independent Review Prompt

```text
Use the reviewer subagent to review the current diff for task <TASK-ID>.

Read AGENTS.md, the task acceptance criteria, the diff, and the governing contracts/tests.
Check correctness, regressions, security, authorization, input validation, test quality, architecture, performance, and documentation.
Report findings by severity with file/line references, impact, and a concrete recommendation.
State clearly whether the change is approved, approved with conditions, or requires changes.
Do not edit files. Do not run destructive commands. Do not expose secrets.
```

## 4. Security Audit Prompt

```text
Use the security-auditor subagent to audit <TASK-ID or scope>.

Read AGENTS.md, docs/SECURITY.md, docs/SCHEMA_API.md, docs/DEPLOYMENT.md, and the relevant diff/configuration.
Audit authentication, authorization, input/output handling, secrets, dependencies, file uploads, rate limits, logging, and deployment permissions.
Report findings by severity with evidence, impact, remediation, and retest criteria.
Redact secrets and personal data. Do not exploit production systems. Do not change security policy.
```

## 5. Release Check Prompt

```text
Use the release-check skill to prepare release <VERSION> for task <TASK-ID>.

Read AGENTS.md, docs/DEPLOYMENT.md, docs/TESTING.md, docs/SECURITY.md, docs/TASKS.md, docs/CHANGELOG.md, and docs/KNOWN_ISSUES.md.
Verify the full quality gate, build artifact traceability, migrations and rollback, security status, staging smoke tests, observability, and release notes.
Do not deploy to production without explicit approval.
Report the release checklist, evidence, remaining risks, and rollback procedure.
```

## 6. Session Handoff Prompt

```text
Update .agent/sessions/HANDOFF.md for the work completed in this session.

Include:
- Objective
- Completed work
- Pending work
- Important decisions
- Verification evidence (commands and actual results)
- Risks and blockers
- Files changed
- Next recommended task
- Notes for the next agent

Use facts, not intentions. Do not include secrets or personal data.
Also update docs/TASKS.md with the real status and evidence.
```

## 7. Prompt Rules

- Do not duplicate the rules from `AGENTS.md`; reference them.
- Include the task ID, scope, and expected output.
- State what is forbidden when the task is high-risk.
- Require evidence, not confidence.
- Keep prompts short enough to leave room for task context.
- Update these prompts when the workflow changes; do not let them drift.
