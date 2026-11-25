# Framework Documentation Map

This directory contains the **universal** engineering rules installed by `agentic-init`. Project facts are generated from `framework/templates/` and belong to the target repository; they are never stored here.

## Documents

| Document | Responsibility |
| --- | --- |
| [`AGENT_WORKFLOW.md`](AGENT_WORKFLOW.md) | End-to-end lifecycle, roles, protocols, worktrees, adoption levels |
| [`PROMPTS.md`](PROMPTS.md) | Reusable entry prompts with `{{PROJECT_NAME}}` placeholders |
| [`TASKS.md`](TASKS.md) | Task-system rules (the target backlog is generated separately) |
| [`PRD.md`](PRD.md) | Product requirements template |
| [`ADR.md`](ADR.md) | ADR template and decision-log format |
| [`SYSTEM_ARCHITECTURE.md`](SYSTEM_ARCHITECTURE.md) | System design template |
| [`SCHEMA_API.md`](SCHEMA_API.md) | Database and API contract template |
| [`UI_UX.md`](UI_UX.md) | Design system template |
| [`TESTING.md`](TESTING.md) | Testing strategy and evidence rules |
| [`SECURITY.md`](SECURITY.md) | Security policy and checklist |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | Environments, CI/CD, rollback |
| [`GLOSSARY.md`](GLOSSARY.md) | Shared terminology |

## Rules

- One source of truth per concern; link, do not copy.
- `{{...}}` markers are rendered by the installer. Unrendered markers in an installed project are a defect.
- Do not record target-project secrets, private URLs, or personal data in framework files.
- Bootstrap-era source files are excluded from this repository and from every installation.
