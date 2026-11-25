# Database Schema and API Contract

> **Status:** Draft — no database schema or API exists yet.
> **Owner:** TBD
> **Last updated:** {{INSTALL_DATE}}
> **Source of truth for:** entities, relationships, database conventions, API contracts, validation, permissions.
> **Related:** [`SYSTEM_ARCHITECTURE.md`](SYSTEM_ARCHITECTURE.md), [`SECURITY.md`](SECURITY.md), [`TESTING.md`](TESTING.md).

All product-specific entities and endpoints are `TBD`. The conventions below are **proposed defaults** and require confirmation when the stack is selected.

---

## 1. Contract Principles

1. **Contract first.** Agree on the schema and API before parallel frontend/backend implementation.
2. **Explicit versions.** API versions and migration paths are documented.
3. **Backward compatibility.** Breaking changes require a version bump, migration plan, and approval.
4. **Validate at boundaries.** Every request is validated before business logic.
5. **Deny by default.** Every protected resource declares its authorization rule.
6. **No secrets in contracts.** Examples use synthetic data only.
7. **Schema changes go through migrations.** No manual production schema edits.

---

## 2. Database Conventions (Proposed)

| Topic | Proposed convention | Confirm? |
| --- | --- | --- |
| Table naming | `snake_case`, plural | TBD |
| Column naming | `snake_case` | TBD |
| Primary keys | Stable, non-reused identifier | TBD |
| Foreign keys | Explicit constraints and indexes | TBD |
| Timestamps | `created_at`, `updated_at` in UTC | TBD |
| Soft delete | Only when a real requirement exists; document retention | TBD |
| Money | Integer minor units or decimal; never floating point | TBD |
| Enums | Constrained values; migration path for changes | TBD |
| Sensitive data | Encrypted at rest where required; minimized | TBD |
| Audit fields | Actor, action, timestamp for sensitive changes | TBD |
| Indexes | Add for measured query patterns, not speculation | TBD |
| Migrations | Forward and rollback strategy; tested on a copy | TBD |

---

## 3. Entity Model

### Entity Template

| Field | Value |
| --- | --- |
| Entity | TBD |
| Purpose | TBD |
| Owner | TBD |
| Key fields | TBD |
| Relationships | TBD |
| Sensitive fields | TBD |
| Retention | TBD |
| Status | Draft |

### Entity Catalog

| Entity | Purpose | Key relationships | Status |
| --- | --- | --- | --- |
| TBD | TBD | TBD | Not designed |

### Relationship Diagram

Placeholder until entities are defined:

```mermaid
erDiagram
    ENTITY_A ||--o{ ENTITY_B : "TBD"
```

---

## 4. API Conventions (Proposed)

| Topic | Proposed convention | Confirm? |
| --- | --- | --- |
| Style | JSON over HTTPS; REST unless requirements justify another style | TBD |
| Base path | `/api/v1` | TBD |
| Resource naming | Plural nouns, lowercase, hyphenated | TBD |
| Versioning | URL major version; additive changes preferred | TBD |
| Authentication | TBD (session, token, OAuth, etc.) | TBD |
| Authorization | Deny by default; explicit per endpoint | TBD |
| Request validation | Schema validation; reject unknown fields where safe | TBD |
| Error format | Stable error envelope with machine-readable code | TBD |
| Pagination | Cursor-based for large/ordered collections | TBD |
| Filtering / sorting | Explicit allowlist; no raw query passthrough | TBD |
| Idempotency | Required for retryable writes where applicable | TBD |
| Rate limiting | Auth and expensive endpoints protected | TBD |
| Dates | ISO 8601 UTC | TBD |
| IDs | Opaque, stable strings or integers | TBD |
| File uploads | Type/size validation, malware scanning, isolated storage | TBD |

---

## 5. Error Envelope (Proposed)

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Request validation failed.",
    "details": [
      { "field": "email", "code": "INVALID", "message": "Enter a valid email address." }
    ],
    "request_id": "req_..."
  }
}
```

Rules:

- Do not leak stack traces, SQL, internal paths, or secrets.
- Use stable machine-readable codes.
- Include a request ID for support and observability.
- Document every error code used by an endpoint.

---

## 6. Endpoint Catalog

| Method | Path | Purpose | Auth | Request | Response | Status |
| --- | --- | --- | --- | --- | --- | --- |
| TBD | TBD | TBD | TBD | TBD | TBD | Not designed |

### Endpoint Contract Template

```markdown
### METHOD /api/v1/resource

- **Purpose:** TBD
- **Authentication:** TBD
- **Authorization:** TBD
- **Request schema:** TBD
- **Success response:** TBD
- **Error responses:** TBD
- **Idempotency:** TBD
- **Rate limit:** TBD
- **Audit event:** TBD
- **Tests:** TBD
```

---

## 7. Validation and Permissions

For each endpoint, document:

- Required and optional fields.
- Types, formats, lengths, ranges, and normalization.
- Server-side authorization rule.
- Tenant or ownership boundary, if any.
- Sensitive fields and redaction rules.
- Audit event.
- Rate limit and abuse controls.

Validation rules must be enforced server-side even when the client also validates.

---

## 8. Contract Change Process

1. Update this document with the proposed contract.
2. Record a breaking-change decision in [`ADR.md`](ADR.md) if needed.
3. Update tests and generated clients, if any.
4. Add a migration or versioning plan.
5. Obtain approval for breaking or destructive changes.
6. Update [`CHANGELOG.md`](CHANGELOG.md) and the task evidence.

---

## 9. Open Questions

- [ ] What are the core entities and relationships?
- [ ] What are the tenancy and ownership boundaries?
- [ ] What are the authentication and session models?
- [ ] Which endpoints are public, authenticated, or admin-only?
- [ ] What are the pagination, filtering, and sorting requirements?
- [ ] What are the retry and idempotency requirements?
- [ ] What data is sensitive, regulated, or subject to retention?
- [ ] What are the expected request volumes and latency targets?
