# Tasks and Execution Backlog

> **Status:** Universal task-system rules. The generated target backlog lives in `docs/TASKS.md` of the installed project.
> **Source of truth for:** task scope, dependencies, acceptance criteria, status, verification evidence.
> **Rules:** [`AGENTS.md`](../AGENTS.md) in the installed project. **Workflow:** [`AGENT_WORKFLOW.md`](AGENT_WORKFLOW.md).

This is a mini project-management system, not a checklist. A task exists to produce a verified outcome. `agentic-init` installs the rules here and an empty, project-owned backlog from `templates/TASKS.md`; existing task history is never replaced.

---

## 1. Task ID Convention

`AREA-NNN`

- `AREA` is a short uppercase domain: `SETUP`, `AUTH`, `API`, `UI`, `DB`, `QA`, `SEC`, `OPS`, `DOCS`, `META`.
- `NNN` is a zero-padded sequence within the area.
- IDs are never reused.
- One task has one owner and one primary outcome.

---

## 2. Status Model

```text
BACKLOG → READY → IN PROGRESS → IN REVIEW → VERIFIED
                         ↑            │
                         └────────────┘  (verification failed)
Any state → BLOCKED
```

| Status | Meaning |
| --- | --- |
| `BACKLOG` | Captured but not ready to start |
| `READY` | Scope, dependencies, context, and acceptance criteria are clear |
| `IN PROGRESS` | One owner is actively working |
| `IN REVIEW` | Implementation complete; verification or independent review pending |
| `VERIFIED` | Acceptance criteria and required checks passed; evidence recorded |
| `BLOCKED` | Requires a decision, access, dependency, or external change |

**Never mark a task `VERIFIED` without evidence.** If a check is not configured, report it as not configured; do not treat it as passed. A quality-gate result of `INCOMPLETE` is not a pass.

---

## 3. Priority

| Priority | Meaning |
| --- | --- |
| `P0` | Blocks the project or a release; do first |
| `P1` | Important for the current milestone |
| `P2` | Normal backlog |
| `P3` | Nice to have; defer unless capacity allows |

---

## 4. Definition of Ready

A task may move to `READY` only when:

- [ ] The outcome is clear and valuable.
- [ ] Scope and non-goals are stated.
- [ ] Acceptance criteria are specific and testable.
- [ ] Dependencies are resolved or explicitly available.
- [ ] Required documentation and access exist.
- [ ] Affected modules/files are identified.
- [ ] Risks and approval needs are known.
- [ ] Verification approach is defined.

---

## 5. Definition of Done

A task may move to `VERIFIED` only when:

- [ ] Every acceptance criterion is met.
- [ ] Relevant tests, lint, type checks, and build pass, or the task owner approved a written waiver naming the missing check, the reason, and the residual risk. `Not configured` is not a pass.
- [ ] Migration checks pass if the schema or data changed.
- [ ] Security implications were reviewed.
- [ ] Independent review findings were addressed or explicitly accepted.
- [ ] `docs/TASKS.md` has evidence.
- [ ] `CHANGELOG.md` and affected docs are updated.
- [ ] The handoff is updated.
- [ ] The change is deliberate and reversible.

---

## 6. Required Task Fields

Every task must include:

- Status.
- Priority.
- Phase.
- Owner.
- Dependencies.
- Affected modules.
- Implementation steps.
- Acceptance criteria.
- Verification.
- Notes/risks.

Large tasks must link to a plan in `.agent/plans/`. Verification reports belong in `.agent/reports/`.

---

## 7. Task Template

Copy this into the backlog. Do not use it as a live task without filling every field.

```markdown
### AREA-001 — Short outcome-oriented title

- **Status:** BACKLOG
- **Priority:** P1
- **Phase:** 1 — Discovery
- **Owner:** TBD
- **Dependencies:** None
- **Affected modules:** `path/to/module`, `docs/FILE.md`
- **Implementation:**
  - Step one.
  - Step two.
- **Acceptance criteria:**
  - [ ] Observable, testable outcome.
  - [ ] Failure/edge behavior is defined.
- **Verification:**
  - [ ] `command` — expected result.
  - [ ] Manual check — expected result.
- **Evidence:** Link or paste the actual result.
- **Risks / notes:** TBD.
```

---

<!-- Sections 8–9 are generated per project from templates/TASKS.md and are not stored here. -->

## 10. Work-in-Progress Rules

- One atomic task per writer agent.
- Do not start a dependent task before its prerequisites are `VERIFIED`.
- Do not start implementation before the relevant contract, design, and quality-gate tasks are `VERIFIED`.
- If a task grows beyond its scope, split it and create a new task.
- A blocked `P0` task must be reported at session start.
- Review and verification are separate from implementation.

## 11. Evidence Rules

Evidence must include:

- The exact command or manual check.
- The environment, if relevant.
- The actual result, including failures.
- A link to a report in `.agent/reports/` when the output is long.

Do not write "tested" without saying what was tested and what happened.
