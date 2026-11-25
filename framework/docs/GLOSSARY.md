# Glossary

> **Status:** Living document. Domain terms are `TBD` until discovery defines them.
> **Purpose:** Keep humans and agents using the same language.
> **Rule:** Add a term when it affects requirements, architecture, tasks, or tests.

## 1. Domain Terms

| Term | Definition | Notes |
| --- | --- | --- |
| {{PROJECT_NAME}} | The target project name, rendered by `agentic-init` from verified installation input. | Never guess a product definition. |
| TBD | Not decided yet. | Replace only with verified information or an explicit decision. |
| User | A person who uses the product. Specific roles are `TBD`. | Define personas in the PRD. |
| Customer | A person or organization that pays for or owns the account. | Clarify the distinction when billing is defined. |
| Tenant | An isolated customer boundary in a multi-tenant system. | Only if multi-tenancy is required. |
| Actor | A human, service, or system that performs an action. | Use in threat models and flows. |
| Resource | A domain object that can be created, read, updated, or deleted. | Define ownership and permissions. |
| Workspace | A container for users and resources. | Clarify if the product uses this concept. |

## 2. Engineering Terms

| Term | Definition |
| --- | --- |
| Agent | An AI system that reads context, makes decisions, and uses tools to complete work. |
| Main agent | The orchestrating agent that owns implementation, integration, and final reporting. |
| Subagent | A child agent launched for a bounded task, usually read-only review or research. |
| Context | The instructions, documents, code, and task details an agent needs to act correctly. |
| Context engineering | Designing what an agent reads, when, and in what form to produce reliable work. |
| Skill | A reusable procedure with activation conditions, steps, constraints, and verification. |
| Task | An atomic unit of work with an ID, acceptance criteria, dependencies, and evidence. |
| Atomic task | A task small enough to implement, verify, and review as one coherent change. |
| Acceptance criteria | Observable conditions that must be true for a task to be complete. |
| Verification | The checks that produce evidence that acceptance criteria are met. |
| Quality gate | A deterministic check that must pass before work is accepted. |
| Evidence | The command, environment, result, and artifacts that prove verification. |
| Definition of Ready | Conditions that make a task safe to start. |
| Definition of Done | Conditions that make a task eligible for `VERIFIED`. |
| ADR | Architecture Decision Record: context, decision, consequences, alternatives. |
| PRD | Product Requirements Document: problem, users, scope, requirements, success metrics. |
| Contract | An agreed interface between components, such as an API or schema. |
| Migration | A versioned change to database structure or data. |
| Rollback | A documented way to return to a previous working state. |
| Worktree | A separate working directory attached to the same Git repository. |
| Handoff | A written session summary that lets the next agent continue without conversation history. |
| Regression | A defect that breaks behavior that previously worked. |
| Smoke test | A small set of checks that verifies a deployment is basically alive. |
| Flaky test | A test that passes and fails nondeterministically. |
| Threat model | A structured analysis of assets, actors, trust boundaries, and threats. |
| RPO | Recovery Point Objective: acceptable amount of data loss measured in time. |
| RTO | Recovery Time Objective: acceptable time to restore service. |
| SBOM | Software Bill of Materials: inventory of components in a build. |
| Conventional Commits | A commit message convention such as `feat(scope): summary`. |
| WIP | Work in progress. |

## 3. Status Terms

| Term | Meaning |
| --- | --- |
| `BACKLOG` | Captured, not ready to start. |
| `READY` | Scope, dependencies, and acceptance criteria are clear. |
| `IN PROGRESS` | Actively being implemented by one owner. |
| `IN REVIEW` | Implementation complete; verification or review pending. |
| `VERIFIED` | Acceptance criteria and checks passed with evidence. |
| `BLOCKED` | Waiting on a decision, access, dependency, or external change. |

## 4. Naming Rules

- Use the term exactly as defined here in docs, tasks, code, and tests.
- Add the domain meaning when a common word has a product-specific meaning.
- Do not use synonyms for the same concept in requirements or contracts.
- When a term changes, update this glossary and the affected documents in the same change.
