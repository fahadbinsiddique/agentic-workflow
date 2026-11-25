# Project Profile

> **This file is the fast-access source of truth for current project facts.**
> Keep it short. Update it whenever the stack, commands, environments, or ownership changes.
> Product behavior belongs in [`PRD.md`](PRD.md); architecture rationale belongs in [`ADR.md`](ADR.md).

**Last verified:** {{INSTALL_DATE}}
**Status:** {{PROJECT_STATUS}}
**Repository state:** {{REPOSITORY_STATE}}

## 1. Identity

| Field | Value |
| --- | --- |
| Project name | {{PROJECT_NAME}} |
| One-line description | TBD |
| Product owner | TBD |
| Technical owner | TBD |
| Repository | {{REPOSITORY_STATE}} |
| License | TBD |
| Primary language | TBD |
| Timezone | TBD |
| Supported locales | TBD |

## 2. Technology Stack

| Area | Choice | Status |
| --- | --- | --- |
| Backend framework | TBD | Not selected |
| Frontend framework | TBD | Not selected |
| Database | TBD | Not selected |
| Cache / queue | TBD | Not selected |
| Authentication | TBD | Not selected |
| Hosting / cloud | TBD | Not selected |
| Containerization | TBD | Not selected |
| CI/CD | {{CI_SYSTEM}} | {{CI_STATUS}} |
| Observability | TBD | Not selected |
| Package manager | TBD | Not selected |

**Rule:** Do not fill this table with assumptions. A stack choice requires an accepted ADR in [`ADR.md`](ADR.md) and approval under [`../AGENTS.md`](../AGENTS.md).

## 3. Commands

These commands are the contract used by agents and hooks. Fill them only after the stack is selected.

| Purpose | Command | Status |
| --- | --- | --- |
| Install dependencies | TBD | Not configured |
| Run development server | TBD | Not configured |
| Format | TBD | Not configured |
| Lint | TBD | Not configured |
| Type check | TBD | Not configured |
| Unit tests | TBD | Not configured |
| Integration tests | TBD | Not configured |
| End-to-end tests | TBD | Not configured |
| Build | TBD | Not configured |
| Database migration | TBD | Not configured |
| Migration consistency check | TBD | Not configured |
| Security scan | TBD | Not configured |
| Dependency audit | TBD | Not configured |

The quality gate reads executable commands from [`../.agent/quality.conf`](../.agent/quality.conf). Keep this table and that file consistent.

## 4. Environments

| Environment | Purpose | URL / host | Status |
| --- | --- | --- | --- |
| Local | Development and tests | `localhost` (TBD) | Not configured |
| Development | Shared integration | TBD | Not configured |
| Staging | Production-like verification | TBD | Not configured |
| Production | Live users | TBD | Not configured |

Deployment, secrets, rollback, and observability details belong in [`DEPLOYMENT.md`](DEPLOYMENT.md).

## 5. Quality Gate Status

| Gate | Current state |
| --- | --- |
| Documentation and link validation | Active: `bash scripts/validate-docs.sh` |
| Documentation-only gate | Active: `bash scripts/quality-gate.sh --docs-only` (explicit bootstrap waiver) |
| Formatting | Not configured |
| Lint | Not configured |
| Type checking | Not configured |
| Tests | Not configured |
| Build | Not configured |
| Migration consistency | Not configured |
| Security scan | Not configured |

During bootstrap, `--docs-only` validates documentation and says so explicitly. A `--fast` or `--full` run returns `INCOMPLETE` (exit 2) while no application check is configured; it never reports `PASS`. After stack selection, configure `.agent/quality.conf` and switch hooks and CI from `--docs-only` to the real gate.

## 6. Source of Truth

| Concern | File |
| --- | --- |
| Agent rules and approval matrix | [`../AGENTS.md`](../AGENTS.md) |
| Full workflow and roles | [`AGENT_WORKFLOW.md`](AGENT_WORKFLOW.md) |
| Reusable session and task prompts | [`PROMPTS.md`](PROMPTS.md) |
| Product requirements | [`PRD.md`](PRD.md) |
| Architecture decisions | [`ADR.md`](ADR.md) |
| System design | [`SYSTEM_ARCHITECTURE.md`](SYSTEM_ARCHITECTURE.md) |
| Database and API contract | [`SCHEMA_API.md`](SCHEMA_API.md) |
| UI/UX and design system | [`UI_UX.md`](UI_UX.md) |
| Tasks and evidence | [`TASKS.md`](TASKS.md) |
| Testing strategy | [`TESTING.md`](TESTING.md) |
| Security policy | [`SECURITY.md`](SECURITY.md) |
| Deployment and rollback | [`DEPLOYMENT.md`](DEPLOYMENT.md) |
| Change history | [`CHANGELOG.md`](CHANGELOG.md) |
| Known issues and debt | [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md) |
| Terminology | [`GLOSSARY.md`](GLOSSARY.md) |

## 7. Update Protocol

Update this file when:

- The technology stack or a major dependency is selected.
- A command or tool version changes.
- An environment is added, renamed, or retired.
- Ownership changes.
- A quality gate becomes active or strict.

Do not record secrets, credentials, private URLs, or personal data here.
