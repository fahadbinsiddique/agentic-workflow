# System Architecture

> **Status:** Draft — no application components exist yet.
> **Owner:** TBD
> **Last updated:** {{INSTALL_DATE}}
> **Source of truth for:** components, boundaries, data flow, integrations, deployment topology, quality attributes.
> **Decisions:** [`ADR.md`](ADR.md). **Contracts:** [`SCHEMA_API.md`](SCHEMA_API.md). **Current facts:** [`PROJECT_PROFILE.md`](PROJECT_PROFILE.md).

---

## 1. Current State

The repository currently contains:

- Engineering documentation and agent instructions.
- Reusable skills and read-only specialist agents.
- Validation, quality-gate, hook, and handoff scripts.
- Bootstrap CI workflows.

There is **no application runtime, database, API, or UI** yet. The system architecture below is a target structure to be completed after the stack-selection and architecture-definition tasks are `VERIFIED`.

---

## 2. Architecture Principles

1. **Requirements before technology.** Architecture follows the PRD and constraints, not familiarity.
2. **Explicit boundaries.** Components have clear responsibilities and contracts.
3. **Contract-first integration.** API and data contracts are agreed before parallel work.
4. **Secure by default.** Deny by default, validate at trust boundaries, least privilege.
5. **Observable by default.** Logs, metrics, traces, and health checks are designed in, not bolted on.
6. **Reversible changes.** Migrations, deployments, and feature flags have rollback paths.
7. **Simplicity first.** Add components only when a measured requirement justifies them.
8. **One source of truth.** Architecture decisions are recorded in ADRs; contracts in `SCHEMA_API.md`.

---

## 3. System Context (Target)

The diagram is a placeholder. Replace it with the real system context after discovery.

```mermaid
flowchart LR
    U[User] -->|HTTPS| WEB[Web / Client]
    WEB -->|API| APP[Application Server]
    APP --> DB[(Database)]
    APP --> CACHE[(Cache / Queue)]
    APP --> EXT[External Services]
    ADMIN[Admin / Operations] --> APP
```

**Open questions:**

- Who are the actors?
- Which external systems are mandatory?
- Which data is sensitive?
- What are the trust boundaries?
- Which operations are synchronous vs asynchronous?

---

## 4. Components

| Component | Responsibility | Technology | Owner | Status |
| --- | --- | --- | --- | --- |
| Web client | TBD | TBD | TBD | Not started |
| API / application server | TBD | TBD | TBD | Not started |
| Background worker | TBD | TBD | TBD | Not started |
| Database | TBD | TBD | TBD | Not started |
| Cache / queue | TBD | TBD | TBD | Not started |
| Object storage | TBD | TBD | TBD | Not started |
| Identity / auth | TBD | TBD | TBD | Not started |
| Observability | TBD | TBD | TBD | Not started |

### Component Rules

- Each component has one primary responsibility.
- Cross-component calls use documented contracts.
- A component does not reach into another component's database or private internals.
- Shared code is justified by real reuse, not speculation.

---

## 5. Data Flow

### Flow Template

For each important flow, document:

1. Trigger.
2. Input and validation.
3. Authorization check.
4. Business logic and transaction boundary.
5. Persistence and side effects.
6. Response or event.
7. Failure handling and retry behavior.
8. Audit/logging.

### Current Flows

**TBD.** Define the critical user and system flows after the PRD is complete.

---

## 6. Data Stores

| Store | Purpose | Data classification | Retention | Backup / recovery |
| --- | --- | --- | --- | --- |
| Primary database | TBD | TBD | TBD | TBD |
| Cache | TBD | TBD | TBD | TBD |
| Queue | TBD | TBD | TBD | TBD |
| Object storage | TBD | TBD | TBD | TBD |
| Analytics | TBD | TBD | TBD | TBD |

Schema details belong in [`SCHEMA_API.md`](SCHEMA_API.md). Security and privacy rules belong in [`SECURITY.md`](SECURITY.md).

---

## 7. Integrations

| Integration | Direction | Protocol | Authentication | Failure behavior | Owner |
| --- | --- | --- | --- | --- | --- |
| TBD | TBD | TBD | TBD | TBD | TBD |

Integration rules:

- Timeouts, retries, and circuit breakers are explicit.
- Webhooks are authenticated and idempotent.
- External failures do not corrupt local state.
- Secrets are stored outside source control.

---

## 8. Deployment Topology (Target)

**TBD.** Document:

- Environments and their purpose.
- Network boundaries.
- Runtime services and scaling model.
- Managed vs self-hosted components.
- Static assets and CDN.
- Background jobs and schedules.
- Secrets and configuration sources.

Deployment procedures belong in [`DEPLOYMENT.md`](DEPLOYMENT.md).

---

## 9. Cross-Cutting Concerns

| Concern | Decision / standard | Status |
| --- | --- | --- |
| Authentication | TBD | Not selected |
| Authorization | TBD; deny by default | Draft principle |
| Input validation | Validate at every trust boundary | Draft principle |
| Error handling | Consistent error envelope; no leaked internals | Draft principle |
| Logging | Structured logs; no secrets or unnecessary PII | Draft principle |
| Metrics | Request, error, latency, saturation, business metrics | Draft principle |
| Tracing | TBD | Not selected |
| Configuration | Environment-based; no secrets in source | Draft principle |
| Background jobs | TBD | Not selected |
| Caching | TBD; explicit invalidation | Not selected |
| Rate limiting | TBD; protect auth and expensive endpoints | Draft principle |
| Feature flags | TBD | Not selected |
| Accessibility | WCAG 2.2 AA target | Proposed |

---

## 10. Quality Attributes

Replace targets with measurable values from the PRD.

| Attribute | Target | Design response | Verification |
| --- | --- | --- | --- |
| Performance | TBD | TBD | Load test / profiling |
| Availability | TBD | TBD | Monitoring / failover test |
| Scalability | TBD | TBD | Load test |
| Security | TBD | Threat model + controls | Security review |
| Privacy | TBD | Data minimization + retention | Audit |
| Reliability | TBD | Retries, idempotency, backups | Failure injection |
| Maintainability | TBD | Boundaries + tests + docs | Review |
| Operability | TBD | Health checks + runbooks | Drill |

---

## 11. Failure Modes and Resilience

| Failure | Impact | Detection | Mitigation | Recovery |
| --- | --- | --- | --- | --- |
| Database unavailable | TBD | TBD | TBD | TBD |
| External API timeout | TBD | TBD | TBD | TBD |
| Queue backlog | TBD | TBD | TBD | TBD |
| Bad deployment | TBD | TBD | TBD | Rollback |
| Data corruption | TBD | TBD | TBD | Backup restore |
| Credential leak | TBD | TBD | TBD | Rotation + audit |

---

## 12. Architecture Constraints

- Must follow [`ADR.md`](ADR.md).
- Must preserve API and data compatibility unless a versioned change is approved.
- Must pass the quality gate and security review.
- Must not introduce a new infrastructure component without an ADR.
- Must not store secrets in the repository.
- Must be deployable and rollback-safe.

---

## 13. Open Questions

- [ ] What are the system's trust boundaries?
- [ ] Which components are synchronous vs asynchronous?
- [ ] What are the consistency and transaction requirements?
- [ ] What are the expected load and growth curves?
- [ ] Which data is regulated or sensitive?
- [ ] What is the disaster-recovery target (RPO/RTO)?
- [ ] Which integrations are mandatory for the first release?
- [ ] What is the deployment target and operational model?

---

## 14. Change Process

1. Create or update an ADR for significant architecture decisions.
2. Update this document and affected contracts.
3. Record the task in [`TASKS.md`](TASKS.md).
4. Obtain approval for high-risk changes.
5. Verify with tests, load tests, security review, and deployment checks as applicable.
