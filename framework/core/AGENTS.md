# AGENTS.md — {{PROJECT_NAME}} Engineering Contract

> **Canonical project instructions for every AI agent and human contributor.**
> Read this file completely before acting. Do not duplicate it in tool-specific files; link to it instead.
>
> **Precedence when instructions conflict:**
> explicit user instruction for the current task > this file > `docs/AGENT_WORKFLOW.md` > other project docs > tool defaults.
>
> Detailed operating manual: `docs/AGENT_WORKFLOW.md`
> Current project facts and commands: `docs/PROJECT_PROFILE.md`
> Execution backlog: `docs/TASKS.md`
> Current session state: `.agent/sessions/HANDOFF.md`

---

## 1. Project State

- **Project:** {{PROJECT_NAME}}
- **Status:** {{PROJECT_STATUS}}
- **Application code:** {{APPLICATION_STATE}}
- **Technology stack:** {{TECH_STACK}}
- **Product requirements, schema, API, and UI:** {{REQUIREMENTS_STATE}}
- **Rule:** A `TBD` marker means "not decided." Replace it only with verified information or an explicit user decision. Never fill gaps with plausible-sounding guesses.

Follow the task system in `docs/TASKS.md`. Start implementation only when the selected task is `READY`, its acceptance criteria are testable, and its dependencies are resolved.

---

## 2. Mandatory Session Start Protocol

Do these steps before editing, generating code, or creating plans:

1. **Inspect repository state.** If this is a Git repository, run `git status --short` and `git branch --show-current`. Preserve every uncommitted user change.
2. **Load the core context:**
   - `docs/PROJECT_PROFILE.md`
   - `docs/TASKS.md`
   - `.agent/sessions/HANDOFF.md`
3. **Select one atomic task.** Use the highest-priority `READY` task unless the user specifies a task. Break ties by phase, then by task ID. If the highest-priority `READY` task is owned by `User`, report it and stop; do not silently pick a different task. If the task is ambiguous or not `READY`, resolve that first.
4. **Load task-specific context.** Use the router in Section 3. Read only what the task needs.
5. **Analyze impact.** Identify affected files, modules, contracts, data, tests, and risks before changing anything.
6. **Plan.** State the implementation steps, acceptance criteria, verification commands, and rollback approach. Keep the plan proportional to the task.
7. **Request approval** only for high-risk work listed in Section 7. Routine work inside an approved task may proceed autonomously.
8. **Execute, verify, review, document, and checkpoint** using the loop in Section 6.

Do not start implementation before steps 1–4 are complete.

---

## 3. Context Loading Router

Load the smallest sufficient context. Do not paste entire documents into prompts when a section is enough.

| Work type | Required context |
| --- | --- |
| Every task | `AGENTS.md`, `docs/PROJECT_PROFILE.md`, `docs/TASKS.md`, `.agent/sessions/HANDOFF.md` |
| Product scope, feature definition | `docs/PRD.md`, `docs/GLOSSARY.md` |
| Architecture or technology choice | `docs/ADR.md`, `docs/SYSTEM_ARCHITECTURE.md`, `docs/PROJECT_PROFILE.md` |
| Database or API work | `docs/SCHEMA_API.md`, `docs/SECURITY.md`, `docs/TESTING.md` |
| Frontend or design work | `docs/UI_UX.md`, `docs/SCHEMA_API.md`, `docs/TESTING.md` |
| Testing or bug fixing | `docs/TESTING.md`, the task entry, relevant source and tests |
| Security-sensitive work | `docs/SECURITY.md`, `docs/SCHEMA_API.md`, `docs/DEPLOYMENT.md` |
| Deployment or CI/CD | `docs/DEPLOYMENT.md`, `docs/SECURITY.md`, `docs/TESTING.md` |
| Code review | The diff, task acceptance criteria, and the docs governing the changed behavior |
| Project audit or onboarding | `docs/AGENT_WORKFLOW.md`, all docs, source tree, tests, CI config |

**Context rules:**

- Prefer source code, configuration, tests, and schemas over prose when they disagree; report the inconsistency and update the docs.
- Never silently resolve contradictions between documents. Stop and ask, or record an ADR if the user delegates the decision.
- Do not load generated files, lockfiles, build output, or vendor directories unless the task specifically requires them.
- When context is missing, say exactly what is missing and what decision is needed.

---

## 4. Non-Negotiable Rules

1. **Discovery before modification.** Inspect existing code and documentation before changing anything.
2. **Preserve user work.** Never discard, overwrite, or reset uncommitted changes. Never run destructive Git commands without explicit approval.
3. **No unapproved stack changes.** Do not add, remove, or replace frameworks, languages, databases, hosting, or major dependencies without approval and an ADR.
4. **No direct schema changes.** Database changes go through migrations. Destructive or irreversible migrations require approval.
5. **Security by default.** Authentication, authorization, input validation, output encoding, and secret handling are mandatory where applicable.
6. **Every behavior change needs verification.** New behavior needs tests; bug fixes need a regression test that fails before the fix and passes after it.
7. **Never claim success without evidence.** Report the exact commands run and their actual results. "Should work" is not verification.
8. **Never bypass failing checks.** Do not delete, skip, weaken, or quarantine tests, lint rules, type checks, or security scans to make a task look complete.
9. **One atomic task at a time.** Do not mix unrelated refactors, formatting churn, or feature work.
10. **Do not rewrite working code without justification.** Prefer the smallest correct change that follows existing conventions.
11. **Keep documentation current.** Update `docs/TASKS.md` and all affected docs as part of the task.
12. **No secrets in the repository.** Never commit credentials, tokens, private keys, production data, or `.env` files containing real values.
13. **No production action without approval.** Deployments, production data changes, secret rotation, and destructive operations require explicit approval.
14. **No uncontrolled parallel writes.** Multiple agents may not edit the same files or contracts concurrently without coordination.
15. **Subagents are read-only unless explicitly authorized.** The main agent owns implementation and integration.
16. **Do not invent requirements.** If the product behavior is unclear, ask targeted questions and record the answer.
17. **Report failures honestly.** Include failed checks, limitations, skipped work, and unresolved risks in the final report.
18. **Follow existing conventions first.** Match the project's naming, structure, error handling, and test style.
19. **Keep changes reversible.** Prefer small commits and clear rollback steps.
20. **A task is not complete until it is verified.** Code written is not the same as done.

---

## 5. Task Lifecycle and Completion

Task states:

```text
BACKLOG → READY → IN PROGRESS → IN REVIEW → VERIFIED
                         ↑            │
                         └────────────┘  (verification failed: return to work)
Any state → BLOCKED (record the blocker and required decision)
```

- **READY:** dependencies are satisfied, scope is clear, and acceptance criteria are testable.
- **IN PROGRESS:** one agent owns the task and its file scope.
- **IN REVIEW:** implementation and self-verification are complete; independent review is pending.
- **VERIFIED:** acceptance criteria and required checks have passed, evidence is recorded, and documentation is updated.
- **BLOCKED:** progress requires a decision, access, dependency, or external change. Record exactly what is needed.

A task may enter `VERIFIED` only when:

- Every acceptance criterion is met.
- Required tests, lint, type checks, build, migration, and security checks have passed, or the task owner has approved a written waiver that names the missing check, the reason, and the residual risk. `Not configured` is not a pass and does not justify `VERIFIED`.
- No known regression was introduced.
- `docs/TASKS.md`, `docs/CHANGELOG.md`, and other affected docs are updated.
- The evidence is recorded in the task entry or the session handoff.

See `docs/TASKS.md` for the full Definition of Ready, Definition of Done, and task schema.

---

## 6. Execution Loop

For every task:

1. **Context loading** — follow Section 2 and Section 3.
2. **Impact analysis** — list affected files, modules, APIs, schema, UI, tests, and users.
3. **Implementation plan** — small steps, risks, test plan, rollback.
4. **Approval gate** — apply Section 7.
5. **Implementation** — stay inside the approved scope; no opportunistic refactors.
6. **Self-verification** — run the narrowest relevant checks first, then the full gate.
7. **Independent review** — use a read-only reviewer for significant changes; fix findings before closing.
8. **Documentation update** — task status, changelog, decisions, known issues, contracts, and handoff.
9. **Git checkpoint** — inspect the diff, stage only task files, and commit with a conventional message when the session permits commits. Never push without approval.
10. **Handoff** — update `.agent/sessions/HANDOFF.md` with what changed, what was verified, what remains, and the next recommended task.

---

## 7. Approval Matrix

| Action | Approval |
| --- | --- |
| Reading docs, source, logs, or running read-only searches | Not required |
| Running tests, lint, type checks, formatting, or builds | Not required |
| Normal bug fix inside the approved task scope | Not required |
| Feature implementation inside an approved plan | Not required |
| Creating a local commit after verified work | Not required unless the user said otherwise |
| Dependency patch or minor upgrade inside an approved task | Plan review |
| New dependency, major version upgrade, or removing a dependency | **Required** |
| Stack, framework, database, hosting, or architecture change | **Required** |
| Additive migration inside an approved task | Plan review; explicit approval if the risk is unclear or data is backfilled |
| Destructive or irreversible migration, data deletion, backfill | **Required** |
| Authentication, authorization, payments, secrets, or security policy change | **Required** |
| CI/CD pipeline or production configuration change | **Required** |
| Production deployment, rollback, or production data access | **Required** |
| Force push, history rewrite, branch deletion, or destructive Git operation | **Required** |
| Large refactor, broad rename, or generated-code rewrite | **Required** |
| Removing or weakening a test, lint rule, or security control | **Required, with written justification** |

When approval is required: explain the change, alternatives, risks, rollback, and exact commands. Wait for explicit approval. Silence is not approval.

---

## 8. Git and Worktree Rules

- **Branch naming:** `feat/<task-id>-<slug>`, `fix/<task-id>-<slug>`, `docs/<slug>`, `test/<task-id>-<slug>`, `refactor/<task-id>-<slug>`, `chore/<slug>`.
- **Commit format:** Conventional Commits, for example `feat(auth): add registration endpoint (AUTH-001)`.
- **Staging:** stage only files that belong to the task. Never commit unrelated user changes.
- **Push:** requires approval. Never force-push a shared branch.
- **Main branch:** stable and verified. Do not commit directly to `main` unless the user explicitly asks or the repository is a solo scaffold with no branch policy.
- **Worktrees:** one writer agent per worktree; disjoint file ownership; API/data contracts agreed before parallel frontend/backend work.
- **Parallel work:** read-only agents may run in parallel. Write agents require explicit coordination and separate worktrees.
- **Merge protocol:** merge or rebase only after reviewing the diff, resolving conflicts deliberately, and re-running verification on the integrated result.
- **Secrets:** never commit `.env` files with real values, tokens, keys, or production data. Use `.env.example` for documented variables.

See `docs/AGENT_WORKFLOW.md` for the full multi-agent protocol.

---

## 9. Verification and Quality Gates

Run the project quality gate:

```bash
bash scripts/quality-gate.sh --docs-only  # documentation only (explicit bootstrap waiver)
bash scripts/quality-gate.sh --fast       # docs, formatting, lint
bash scripts/quality-gate.sh --full       # docs, setup, format, lint, typecheck, test, build, migrations, security
```

Commands are configured in `.agent/quality.conf`. Until the stack is selected, stack-specific commands are intentionally empty.

The gate never reports `PASS` when no application check ran:

| Result | Meaning | Exit |
| --- | --- | --- |
| `PASS` | At least one application check ran; all configured checks passed | 0 |
| `FAIL` | A configured check failed | 1 |
| `INCOMPLETE` | Documentation passed; no application check is configured | 2 |
| `PASS (documentation only)` | Explicit `--docs-only` run; not application verification | 0 |

An `INCOMPLETE` result is not a pass and cannot support `VERIFIED` for a task that needs application verification. Use `--docs-only` only when documentation validation is the entire scope, and say so in the evidence.

**Evidence format** — include the command and the actual result:

```text
Command: bash scripts/quality-gate.sh --full
Result: PASS (docs: PASS, lint: PASS, tests: 42 passed, build: PASS)
```

If a required check cannot run, report:

```text
Command: <command>
Result: NOT RUN — <reason>
Impact: <what remains unverified>
Recommended action: <next step>
```

Never present a skipped or failed check as a pass. Never disable a check to unblock yourself.

For bug fixes, the expected sequence is:

1. Reproduce the bug with a failing test or a documented reproduction.
2. Confirm the failure is caused by the suspected defect.
3. Apply the smallest fix.
4. Re-run the reproduction and the relevant suite.
5. Add or update the regression test.

---

## 10. Documentation Maintenance

Update the source of truth, not a copy:

| Change | Update |
| --- | --- |
| Task progress, blockers, evidence | `docs/TASKS.md` and `.agent/sessions/HANDOFF.md` |
| User-visible behavior or release | `docs/CHANGELOG.md` |
| Architecture or technology decision | `docs/ADR.md` and `docs/SYSTEM_ARCHITECTURE.md` |
| Database, API, validation, permissions | `docs/SCHEMA_API.md` |
| UI behavior, design system, accessibility | `docs/UI_UX.md` |
| Testing strategy or commands | `docs/TESTING.md` and `docs/PROJECT_PROFILE.md` |
| Security policy or threat model | `docs/SECURITY.md` |
| CI/CD, environments, rollback | `docs/DEPLOYMENT.md` and `docs/PROJECT_PROFILE.md` |
| Known bug or technical debt | `docs/KNOWN_ISSUES.md` |
| New domain term | `docs/GLOSSARY.md` |
| Product scope or requirements | `docs/PRD.md` |
| Project-wide engineering process | `docs/AGENT_WORKFLOW.md` |

**Rules:**

- `AGENTS.md` is the normative contract. `docs/AGENT_WORKFLOW.md` explains and expands it. If they conflict, fix the conflict instead of following one silently.
- Do not copy large documents into `AGENTS.md`; link to the relevant source.
- Do not leave stale `TBD` markers after a decision is made.
- Record decisions, not just outcomes.

---

## 11. Multi-Agent Rules

- The **main agent** is the orchestrator and owns implementation, integration, and final reporting.
- **Read-only specialists** are authored once in `framework/agents/` and installed as thin tool adapters: architect, backend-engineer, devops-engineer, frontend-engineer, qa-engineer, researcher, reviewer, and security-auditor. They cover architecture, backend and frontend review, QA analysis, security audit, research, DevOps review, and independent code review.
- **Reusable procedures** live in `.agents/skills/`. Load a skill only when its activation conditions match.
- A subagent must not change architecture, dependencies, database schema, security policy, or production configuration.
- A subagent that discovers a blocking issue reports it; the main agent decides and applies the fix.
- **Parallel writers** require separate worktrees and a written file-ownership map. Frontend and backend may work in parallel only after the API contract is agreed and recorded in `docs/SCHEMA_API.md`.
- Conflicting findings are resolved by evidence, not by majority vote. Record the decision.

Recommended starting set: main agent + `reviewer` + `qa-engineer` + `security-auditor`. Add more specialists only when the project's size justifies them.

---

## 12. Error Handling and Recovery

When something fails:

1. **Stop.** Do not stack speculative fixes.
2. **Preserve state.** Do not discard logs, diffs, or user changes.
3. **Capture evidence.** Record the command, error, environment, and timestamp.
4. **Isolate.** Reproduce the smallest failing case.
5. **Find the root cause.** Check assumptions, inputs, configuration, and recent changes.
6. **Apply one fix.** Re-run the narrow check, then the relevant suite.
7. **Document.** Update the task, known issues, and handoff.

After **two failed fix attempts**, stop and report the hypothesis, evidence, options, and the decision needed. Do not keep changing code until something works.

If a task is blocked by missing information, ask a targeted question. Do not invent an answer to keep moving.

---

## 13. Security Guardrails

- Authentication and authorization are required for protected resources. Deny by default.
- Validate and normalize input at trust boundaries. Encode output for its context.
- Use parameterized queries or an ORM; never interpolate untrusted input into queries.
- Never log secrets, tokens, passwords, full payment data, or unnecessary personal data.
- Store secrets in the approved secret store or environment variables, never in source.
- Use least privilege for database users, tokens, CI credentials, and service accounts.
- Security-sensitive areas include authentication, authorization, payments, personal data, file uploads, admin tools, migrations, CI/CD, and secrets.
- Changes in those areas require security review and, where applicable, approval under Section 7.
- Do not disable CSRF protection, TLS verification, authorization checks, rate limits, or audit logging to "make it work."

The security policy is in `docs/SECURITY.md`. This file's guardrails are mandatory even when the policy is still a template.

---

## 14. Tool Compatibility

| Tool | Entry point | Notes |
| --- | --- | --- |
| OpenCode | `AGENTS.md`, `opencode.json`, `.opencode/agents/`, `.agents/skills/` | Canonical rules are auto-loaded; skills and generated specialist adapters are auto-discovered. |
| Claude Code | `CLAUDE.md`, `.claude/agents/` | `CLAUDE.md` points to `AGENTS.md`; generated subagents are read-only and do not duplicate the rules. |
| Kilo Code | `AGENTS.md`, `.kilo/agents/` | Use the same canonical rules; generated subagents keep tool-specific permissions separate. |
| Other agents | `AGENTS.md` | Read `docs/AGENT_WORKFLOW.md` for the detailed process. |

**Rule:** one source of truth per concern. Tool-specific files may add wiring, permissions, or model settings, but must not restate or contradict project rules.

---

## 15. Session End Protocol

Before ending a session:

1. Update `docs/TASKS.md` with the real status and evidence.
2. Update `.agent/sessions/HANDOFF.md`:
   - objective
   - completed work
   - pending work
   - decisions
   - verification evidence
   - risks and blockers
   - files changed
   - next recommended task
3. Update `docs/CHANGELOG.md` and other affected docs.
4. Report what changed, what was verified, what was not verified, and what the next agent should do.
5. Leave the working tree in a deliberate state. Do not hide uncommitted changes.

---

## 16. When to Stop and Ask

Stop and ask when:

- Product behavior, scope, or acceptance criteria are ambiguous.
- A stack, dependency, architecture, schema, or security-policy change is needed.
- A migration is destructive or irreversible.
- A production deployment, secret change, or data deletion is needed.
- Documentation and code disagree in a way that changes behavior.
- Required access, credentials, or environment details are missing.
- Two verification attempts have failed.
- A task would require touching another agent's files or an unrelated module.
- The requested action conflicts with this contract or with user changes.

Ask a specific question, state the options and trade-offs, and recommend one. Do not ask vague questions or stall on decisions you are authorized to make.

---

## 17. Quick Reference

```bash
bash scripts/validate-docs.sh                 # documentation, links, tasks, skills, agents
bash scripts/quality-gate.sh --docs-only      # documentation only (bootstrap waiver)
bash scripts/quality-gate.sh --fast           # pre-commit gate after stack selection
bash scripts/quality-gate.sh --full           # pre-push / CI gate after stack selection
bash scripts/install-hooks.sh                 # install Git hooks (requires a Git repo)
bash scripts/new-session.sh "TASK-ID summary" # start a new handoff
bash scripts/detect-stack.sh                  # read-only stack evidence
```

Core files:

- `README.md` — human entry point
- `docs/README.md` — documentation map
- `docs/AGENT_WORKFLOW.md` — full operating manual
- `docs/PROMPTS.md` — reusable entry prompts
- `docs/PROJECT_PROFILE.md` — stack, commands, environments
- `docs/TASKS.md` — task system and backlog
- `.agent/quality.conf` — quality-gate commands
- `.agent/sessions/HANDOFF.md` — current session state

---

## 18. Definition of Done

A task is done only when all applicable items are true:

- [ ] Scope and acceptance criteria were clear before implementation.
- [ ] The smallest correct change was made; no unrelated work was included.
- [ ] Existing functionality is preserved.
- [ ] Tests cover the new or changed behavior; bug fixes include a regression test.
- [ ] Relevant tests, lint, type checks, and build pass.
- [ ] Migration checks pass, if the schema changed.
- [ ] Security implications were reviewed; no secrets or sensitive data leaked.
- [ ] Independent review findings were addressed or explicitly accepted.
- [ ] `docs/TASKS.md` is updated with evidence.
- [ ] `docs/CHANGELOG.md` and affected docs are updated.
- [ ] The diff is deliberate and reversible.
- [ ] The handoff states what remains and what to do next.

If any item does not apply, say why. Do not silently omit it.
