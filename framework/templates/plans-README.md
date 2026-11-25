# Plans

Implementation plans for non-trivial tasks.

## When to Create a Plan

Create a plan when the task:

- Affects multiple modules or contracts.
- Requires a migration, dependency, architecture change, or security-sensitive change.
- Has meaningful sequencing or parallelization.
- Needs approval before implementation.
- Is expected to take more than one work session.

Small fixes can use the task entry instead.

## Naming

```text
YYYY-MM-DD-<TASK-ID>-<slug>.md
```

Example: `YYYY-MM-DD-AUTH-001-registration-api.md`

## Rules

- Use `.agent/templates/plan.md`.
- State the task ID, affected modules, steps, risks, approval needs, verification, and rollback.
- Keep the plan current if the implementation deviates.
- Link the final outcome to the task and report.
- Do not include secrets or personal data.
