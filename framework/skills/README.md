# .agents — Portable Roles and Skills

This directory contains tool-agnostic definitions that can be used by OpenCode, Claude Code, Kilo Code, or another agent runner.

## Skills

Canonical skills live in `.agents/skills/<skill-id>/SKILL.md`.

Each skill has:

- YAML frontmatter with `name` and `description`.
- Activation conditions.
- Required reading.
- Workflow.
- Constraints.
- Verification.
- Output format.

OpenCode auto-discovers this directory. Other tools can load the same `SKILL.md` files manually. Do not duplicate skill content into tool-specific folders.

## Skill Catalog

| ID | Purpose |
| --- | --- |
| `project-audit` | Read-only onboarding and engineering audit |
| `feature-development` | End-to-end feature delivery |
| `backend-api` | Backend endpoint, data, auth, and integration work |
| `frontend-development` | UI, accessibility, responsive behavior, and state |
| `database-migration` | Schema and data migration safety |
| `debugging` | Root-cause investigation and regression prevention |
| `code-review` | Independent diff review |
| `security-audit` | Security and privacy review |
| `release-check` | Release, deployment, and rollback verification |

## Adding a Skill

1. Create `.agents/skills/<lowercase-kebab-id>/SKILL.md`.
2. Add `name` and `description` frontmatter. The description must explain when to use it.
3. Include activation conditions, required reading, workflow, constraints, verification, and output.
4. Keep it reusable across projects; project-specific facts belong in `docs/`.
5. Add supporting scripts or references in the skill directory if needed.
6. Validate with `bash scripts/validate-docs.sh`.

## Roles vs Skills

- A **role** describes who is responsible and what permissions they have.
- A **skill** describes how to perform a class of work.
- Portable role bodies live in `framework/agents/`; generated tool adapters live in `.opencode/agents/`, `.claude/agents/`, and `.kilo/agents/`.
- The canonical role and delegation model is in `docs/AGENT_WORKFLOW.md` and `AGENTS.md`.

## Rules

- Do not include secrets, credentials, or project-specific private data.
- Do not create a skill for a one-off task.
- Do not duplicate rules from `AGENTS.md`; reference them.
- Keep skill IDs lowercase kebab-case and aligned with the directory name.
