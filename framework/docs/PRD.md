# Product Requirements Document (PRD)

> **Status:** Scaffold — product discovery has not started.
> **Owner:** TBD
> **Last updated:** {{INSTALL_DATE}}
> **Source of truth for:** problem, users, scope, functional requirements, non-functional targets, success metrics.
>
> All product-specific content is intentionally `TBD`. Do not invent requirements. Complete the discovery task in [`TASKS.md`](TASKS.md) before implementation.

---

## 1. Problem Statement

**TBD.**

Answer these questions before writing the statement:

- What problem exists today?
- Who experiences it?
- What is the cost of the problem (time, money, risk, frustration)?
- Why are existing solutions insufficient?
- Why is now the right time to solve it?

---

## 2. Vision

**TBD.**

A good vision statement is short, specific, and outcome-oriented. It describes the future state for the user, not the feature list.

---

## 3. Target Users and Personas

| Persona | Role / context | Primary need | Current pain | Success looks like |
| --- | --- | --- | --- | --- |
| TBD | TBD | TBD | TBD | TBD |

### Primary Persona

**TBD.** Describe the person who benefits most, their environment, constraints, and what they need to accomplish.

### Secondary Personas

**TBD.**

### Non-Users / Excluded Audience

**TBD.** State who this product is not for and why.

---

## 4. Jobs to Be Done

| Job ID | When... | I want to... | So I can... |
| --- | --- | --- | --- |
| JTBD-001 | TBD | TBD | TBD |

---

## 5. Scope

### In Scope for the First Release

**TBD.** List capabilities that are required for the first meaningful release.

### Out of Scope

**TBD.** List capabilities that are explicitly deferred or excluded. This prevents scope creep.

### Assumptions

**TBD.** State conditions believed to be true but not yet validated.

### Constraints

**TBD.** Include budget, timeline, team, compliance, platform, integration, and operational constraints.

---

## 6. Functional Requirements

| ID | Requirement | Priority | Acceptance criteria | Status |
| --- | --- | --- | --- | --- |
| PRD-F-001 | TBD | P0 | TBD | Draft |
| PRD-F-002 | TBD | P1 | TBD | Draft |

**Rules:**

- Every requirement needs a unique ID.
- Every `P0` requirement needs testable acceptance criteria.
- A requirement is not "done" until its acceptance criteria and verification pass.
- Link implementation tasks to requirement IDs in [`TASKS.md`](TASKS.md).

---

## 7. Non-Functional Requirements

Targets must be measurable. Replace `TBD` with numbers and measurement methods.

| Area | Requirement | Target | Verification |
| --- | --- | --- | --- |
| Performance | Page/API latency | TBD | TBD |
| Throughput | Requests or jobs per unit time | TBD | TBD |
| Availability | Uptime target | TBD | TBD |
| Scalability | Expected growth and load | TBD | TBD |
| Reliability | Error budget / failure tolerance | TBD | TBD |
| Security | Authentication, authorization, data protection | TBD | Security review + tests |
| Privacy | Personal data handling and retention | TBD | Policy + audit |
| Accessibility | UI accessibility standard | Proposed: WCAG 2.2 AA | Audit + automated checks |
| Compatibility | Browsers, devices, platforms | TBD | Test matrix |
| Observability | Logs, metrics, traces, alerts | TBD | Review |
| Localization | Languages, dates, numbers, direction | TBD | Review |
| Maintainability | Complexity, documentation, test coverage | TBD | Review |
| Backup / recovery | RPO and RTO | TBD | Drill |

---

## 8. Success Metrics

| Metric | Definition | Baseline | Target | Measurement |
| --- | --- | --- | --- | --- |
| TBD | TBD | TBD | TBD | TBD |

Metrics should describe user or business outcomes, not vanity activity.

---

## 9. User Journeys

### Journey 1 — TBD

1. TBD
2. TBD
3. TBD

Include entry point, key decisions, failure states, and completion criteria.

---

## 10. Roadmap

| Phase | Outcome | Key requirements | Exit criteria |
| --- | --- | --- | --- |
| Phase 0 — Discovery | Validated problem and scope | PRD, research, feasibility | Stakeholder approval |
| Phase 1 — MVP | Smallest useful release | TBD | Acceptance criteria + verification |
| Phase 2 — Hardening | Reliability, security, usability | TBD | Quality gates + review |
| Phase 3 — Growth | Scale and new capabilities | TBD | Roadmap review |

Dates are `TBD` until the scope and team capacity are known.

---

## 11. Risks

| Risk | Likelihood | Impact | Mitigation | Owner |
| --- | --- | --- | --- | --- |
| TBD | TBD | TBD | TBD | TBD |

---

## 12. Open Questions

- [ ] Who is the primary user and decision maker?
- [ ] What is the smallest useful release?
- [ ] What is explicitly out of scope?
- [ ] Which integrations are mandatory?
- [ ] What data is sensitive or regulated?
- [ ] What are the performance and availability targets?
- [ ] What is the launch timeline and budget?
- [ ] What does success look like after 30/90/180 days?

---

## 13. Decision Log

Product decisions are recorded in [`ADR.md`](ADR.md) when they affect architecture or technology. Scope decisions that change this PRD must update this document and [`CHANGELOG.md`](CHANGELOG.md).
