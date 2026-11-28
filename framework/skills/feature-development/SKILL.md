---
name: feature-development
description: Use when implementing an approved feature task end-to-end, from context loading and impact analysis through implementation, verification, review, documentation, and handoff.
---

# Feature Development

## Purpose

Deliver one atomic feature outcome with production-quality evidence, without scope creep or unapproved architecture changes.

## Activation Conditions

Use this skill when:

- A task in `docs/TASKS.md` is `READY` and describes a feature.
- The user asks to implement a bounded feature.
- The change spans multiple layers but has clear acceptance criteria.

Do not use this skill when requirements are ambiguous, the task is not `READY`, or the change requires an unapproved architecture or dependency decision.

## Required Reading

- `AGENTS.md`
- `docs/PROJECT_PROFILE.md`
- `docs/TASKS.md`
- `.agent/sessions/HANDOFF.md`
- Product scope in `docs/PRD.md`
- Relevant architecture, contract, security, testing, and UI documents
- Existing source code and tests around the change

## Workflow

1. **Confirm readiness.** Verify the task is atomic, has testable acceptance criteria, and dependencies are satisfied.
2. **Load context.** Read only the documents relevant to the task. State assumptions and gaps.
3. **Analyze impact.** List affected files, modules, API/schema/UI contracts, tests, and rollout risks.
4. **Plan.** Write the steps, verification, and rollback. Use `.agent/plans/` for non-trivial work.
5. **Approval gate.** Apply `AGENTS.md`. Stop for new dependencies, architecture, security policy, destructive data, or production changes.
6. **Implement.** Follow existing conventions. Make the smallest correct change. Add tests as you go.
7. **Self-verify.** Run the narrow checks, then `bash scripts/quality-gate.sh --full`.
8. **Review.** Use an independent read-only reviewer for significant changes. Address findings.
9. **Document.** Update `docs/TASKS.md`, `docs/CHANGELOG.md`, contracts, and the handoff.
10. **Checkpoint.** Review the diff, stage only task files, commit with a conventional message when permitted, and never push without approval.

## Constraints

- One atomic task at a time.
- No unrelated refactors, formatting churn, or cleanup.
- No stack, dependency, schema, or security-policy changes without approval.
- No disabled, skipped, or weakened tests.
- Do not claim completion without evidence.
- Preserve existing behavior unless the task explicitly changes it.

## Verification

- Every acceptance criterion maps to a check or manual verification.
- New behavior has tests; bug fixes include a regression test.
- Lint, type checks, tests, build, migration, and security checks pass or are explicitly reported as unconfigured.
- Independent review findings are resolved or accepted with justification.
- The diff contains only intended changes.

## Output

- Updated task with actual status and evidence.
- Changelog and affected documentation updates.
- Review report if applicable.
- Session handoff with completed, pending, decisions, and next task.
