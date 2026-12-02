---
name: code-review
description: Use when reviewing a branch, diff, or pull request before merge, especially for correctness, regressions, security, tests, architecture, and maintainability.
---

# Code Review

## Purpose

Find defects and risks before they reach the main branch. Review is independent, evidence-based, and read-only.

## Activation Conditions

Use this skill when:

- A task is ready for review.
- A pull request or diff needs approval.
- A significant change affects contracts, security, data, or multiple modules.
- A reviewer is asked to check a specific risk area.

Do not use it to implement fixes; report findings to the main agent.

## Required Reading

- `AGENTS.md`
- The task acceptance criteria in `docs/TASKS.md`
- The diff and affected source/tests
- Relevant contracts, architecture, security, and testing documents
- Recent changes and known issues

## Workflow

1. **Understand the intent.** Read the task and acceptance criteria before reading the diff.
2. **Inspect the diff.** Identify what changed, what did not, and what is missing.
3. **Check correctness.** Trace inputs, outputs, error paths, and edge cases.
4. **Check regressions.** Look for behavior changes outside the task scope.
5. **Check security.** Auth, permissions, input validation, output encoding, secrets, and sensitive data.
6. **Check tests.** Do they assert meaningful behavior? Are failure paths covered? Are they deterministic?
7. **Check architecture.** Boundaries, contracts, coupling, duplication, and consistency with ADRs.
8. **Check operability.** Logging, errors, migrations, configuration, performance, and rollback.
9. **Check documentation.** Are contracts, tasks, changelog, and known issues updated?
10. **Report findings.** Order by severity with file/line references and a clear recommendation.

## Constraints

- Read-only. Do not edit the branch.
- Do not nitpick style if automated formatting handles it.
- Do not approve a change with unverified acceptance criteria.
- Do not accept "tests pass" without seeing the command and result.
- Do not expose secrets or personal data in the review.
- Do not rewrite the author's approach without a concrete correctness or risk reason.

## Verification

- Every finding has a file/line reference and a reason.
- Test gaps are explicitly identified.
- The conclusion states approved, approved with conditions, or changes required.
- Any unresolved critical/high finding blocks approval.

## Output

Use `.agent/templates/report.md`. Include:

- Scope and diff reference.
- Findings by severity.
- Test and verification assessment.
- Contract/architecture/security notes.
- Final recommendation.
- Required follow-up tasks.
