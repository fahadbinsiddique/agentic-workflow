# Reports

Audit, review, QA, security, and verification reports.

## Naming

```text
YYYY-MM-DD-<type>-<slug>.md
```

Examples:

- `YYYY-MM-DD-<slug>.md`
- `2026-12-01-code-review-auth-api.md`
- `2026-12-03-security-audit-auth.md`

## Required Content

- Scope and method.
- Commands and environments.
- Findings with severity and location.
- Evidence and limitations.
- Decision: resolved, accepted, or follow-up task.
- Open questions.

Use `.agent/templates/report.md`.

## Rules

- Do not include secrets, tokens, private keys, production data, or unnecessary personal data.
- Redact sensitive details.
- A report is not a substitute for a task; create a task for every actionable finding.
- Critical and high findings must be resolved or explicitly accepted by the owner.
