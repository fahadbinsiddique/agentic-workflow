# .agent — Runtime Artifacts

This directory contains working artifacts produced while executing the workflow. It is not the project's source of truth; documentation lives in `docs/`.

| Path | Purpose |
| --- | --- |
| `plans/` | Implementation plans for non-trivial tasks |
| `reports/` | Audit, review, QA, security, and verification reports |
| `sessions/` | Session handoffs and archives |
| `hooks/` | Git pre-commit and pre-push entry points |
| `templates/` | Reusable plan, report, and session templates |
| `quality.conf` | Commands used by `scripts/quality-gate.sh` |

## Rules

- Do not store secrets, credentials, tokens, production data, or unnecessary personal data.
- Reports must state the scope, method, evidence, and limitations.
- Plans must state the task ID, affected modules, steps, risks, approval needs, and verification.
- The current handoff is always `.agent/sessions/HANDOFF.md`.
- Archive old handoffs with `scripts/new-session.sh`; do not overwrite history silently.
- Keep artifacts concise. Link to the evidence instead of pasting huge logs.

## Relationship to Other Directories

| Directory | Meaning |
| --- | --- |
| `docs/` | Durable project knowledge and contracts |
| `.agent/` | Per-task execution artifacts |
| `.agents/` | Portable skills |
| `framework/agents/` | Portable read-only role bodies installed by `agentic-init` |
| `.opencode/` | OpenCode-specific agent wiring |
| `.claude/` | Claude Code subagent adapters |
| `.kilo/` | Kilo Code subagent adapters |
| `scripts/` | Deterministic automation |
| `.github/` | CI workflows and repository templates |
