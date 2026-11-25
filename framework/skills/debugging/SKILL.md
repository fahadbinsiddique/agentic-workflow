---
name: Debugging
description: Use when investigating a defect, failing test, regression, unexpected behavior, performance issue, or intermittent failure.
---

# Debugging

## Purpose

Find and fix the root cause of a defect with reproducible evidence, without speculative changes or hidden regressions.

## Activation Conditions

Use this skill when:

- A test, build, or runtime behavior fails.
- A user reports a bug.
- A regression is suspected.
- Performance or reliability is degraded.
- An intermittent failure needs investigation.

## Required Reading

- `AGENTS.md`
- `docs/TESTING.md`
- The relevant task or issue
- Logs, stack traces, reproduction steps, and recent changes
- The affected source and tests

## Workflow

1. **Preserve state.** Do not discard logs, local changes, or failing artifacts.
2. **Reproduce.** Establish the smallest deterministic reproduction, or document why it is nondeterministic.
3. **Capture evidence.** Record command, environment, input, expected vs actual, and timestamp.
4. **Localize.** Narrow the failure by module, layer, input, or recent change.
5. **Form a hypothesis.** State what must be true for the failure to occur.
6. **Test the hypothesis.** Use the smallest experiment; change one variable at a time.
7. **Write a failing test** when the defect is testable.
8. **Fix the root cause.** Prefer the smallest correct change.
9. **Re-run** the reproduction, the regression test, and the relevant suite.
10. **Document.** Update the task, known issues, and handoff. If the bug reached production, note the impact and prevention.

## Constraints

- No shotgun debugging or stacking speculative fixes.
- No disabling, skipping, or weakening tests.
- No unrelated refactors.
- No production data access without approval.
- No logging of secrets or personal data.
- After two failed fix attempts, stop and escalate with evidence and options.

## Verification

- The reproduction fails before the fix and passes after it.
- The regression test is retained.
- The relevant suite passes with no new failures.
- The root cause is explained, not just the symptom.
- Evidence is recorded.

## Output

- Root-cause summary.
- Reproduction and regression test.
- Fix diff and verification evidence.
- Updated task, known issues, and handoff.
