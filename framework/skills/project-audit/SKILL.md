---
name: Project Audit
description: Use when onboarding to an existing repository, before a major initiative, or when asked for a read-only engineering audit of structure, stack, documentation, tests, security, and technical debt.
---

# Project Audit

## Purpose

Build an evidence-based understanding of a repository without changing it. Produce a report that another agent can use to plan work safely.

## Activation Conditions

Use this skill when:

- Starting work in an unfamiliar repository.
- The user asks for an audit, assessment, or onboarding summary.
- A major feature or refactor needs a baseline.
- Documentation and code may disagree.
- Technical debt or security risk needs to be assessed.

Do not use this skill to implement fixes. Create tasks for the findings.

## Required Reading

- `AGENTS.md`
- `docs/PROJECT_PROFILE.md`
- `docs/TASKS.md`
- `.agent/sessions/HANDOFF.md`
- `docs/README.md`
- Relevant source, tests, CI, and configuration files

## Workflow

1. **Preserve state.** Run `git status --short` if this is a Git repository. Do not modify files.
2. **Inventory the repository.** Identify top-level modules, entry points, configuration, scripts, tests, and generated/vendor directories.
3. **Determine the stack.** Read package manifests, lockfiles, runtime versions, build config, and deployment config. Do not guess.
4. **Map documentation to reality.** Check whether `PRD.md`, `ADR.md`, `SCHEMA_API.md`, and `SYSTEM_ARCHITECTURE.md` match the code.
5. **Assess verification.** Identify test frameworks, commands, coverage, CI checks, and gaps.
6. **Assess security surfaces.** Note auth, permissions, secrets handling, input validation, dependency scanning, and risky configuration.
7. **Assess operability.** Check build, deployment, migrations, logging, monitoring, and rollback.
8. **Identify risks and debt.** Rank by severity and impact, with file references.
9. **Write the report** to `.agent/reports/YYYY-MM-DD-project-audit-<slug>.md`.
10. **Create follow-up tasks** in `docs/TASKS.md` for actionable findings, or recommend them to the main agent.

## Constraints

- Read-only. Do not install dependencies, modify files, run migrations, or deploy.
- Do not expose secrets, tokens, or personal data in the report.
- Do not treat missing documentation as proof that behavior is wrong; verify with code and tests.
- Do not invent stack or architecture facts.
- Do not run destructive or production commands.

## Verification

- Every finding cites a file, command, or observable behavior.
- Commands run and their results are recorded.
- Unknowns and limitations are explicit.
- The report distinguishes facts, risks, and recommendations.

## Output

Use `.agent/templates/report.md`. Include:

- Scope and method.
- Stack and structure summary.
- Documentation/code mismatches.
- Test and CI coverage.
- Security and operational risks.
- Technical debt.
- Recommended next tasks.
