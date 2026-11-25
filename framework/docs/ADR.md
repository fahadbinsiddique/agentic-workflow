# Architecture Decision Records (ADR)

> **Status:** Template + decision-log format. Each installed project owns its own ADR log; framework-level decisions are recorded in this repository's `docs/`.
> **Rule:** Record decisions that are costly to reverse, affect multiple modules, or constrain future work.
> **Format:** Context → Decision → Consequences → Alternatives → Follow-up.

## Decision Log

| ADR | Title | Status | Date |
| --- | --- | --- | --- |
| TBD | TBD | Proposed | TBD |

No bootstrap ADRs are published in this repository or installed into targets. Each installed project starts with an empty decision log.

Status values: `Proposed`, `Accepted`, `Rejected`, `Superseded`, `Deprecated`.

---

## ADR Template

Copy this template for a new decision. Number sequentially. Never delete an accepted ADR; supersede it instead.

```markdown
## ADR-XXXX — Title

- **Status:** Proposed
- **Date:** YYYY-MM-DD
- **Deciders:** TBD
- **Related:** TASK-ID, other ADRs

### Context

What problem or constraint requires a decision? Include forces, assumptions, and evidence.

### Decision

What is being decided? State it precisely.

### Consequences

What becomes easier or harder? Include positive, negative, and follow-up consequences.

### Alternatives Considered

What else was considered, and why was it rejected?

### Validation

How will the decision be verified or revisited?
```
