---
name: Backend API Development
description: Use when designing or changing a backend endpoint, data model, authentication or authorization boundary, business rule, or service integration.
---

# Backend API Development

## Purpose

Deliver a secure, contract-first backend change with validation, authorization, error handling, tests, and documentation.

## Activation Conditions

Use this skill when the task involves:

- A new or changed API endpoint.
- A data model, relationship, constraint, or migration.
- Authentication, authorization, tenancy, or permissions.
- Backend business logic or an external integration.

## Required Reading

- `AGENTS.md`
- `docs/PRD.md` for the relevant requirement
- `docs/SCHEMA_API.md` for the contract
- `docs/SECURITY.md`
- `docs/TESTING.md`
- `docs/ADR.md` for relevant decisions
- Existing models, serializers/controllers, services, tests, and migrations

## Workflow

1. **Confirm the contract.** Define request, response, errors, auth, validation, and permissions before implementation.
2. **Check compatibility.** Identify breaking changes and versioning or migration needs.
3. **Design data changes.** Plan the migration, constraints, indexes, and rollback.
4. **Implement validation.** Validate at the boundary; normalize input; reject unsafe values.
5. **Implement authorization.** Deny by default; enforce server-side; test allowed and denied paths.
6. **Implement business logic.** Keep transactions small; handle concurrency and idempotency where relevant.
7. **Implement errors.** Use the documented error envelope; do not leak internals.
8. **Test.** Unit, integration, contract, authorization, validation, and failure paths.
9. **Verify migrations.** Run the consistency check and test apply/rollback on a copy.
10. **Document.** Update `SCHEMA_API.md`, `TASKS.md`, and `CHANGELOG.md`.

## Constraints

- No direct schema changes; use migrations.
- No breaking API change without versioning and approval.
- No secrets, credentials, or production data in code, logs, or tests.
- No unapproved dependency or architecture change.
- No client-side-only authorization.
- No N+1 queries or unbounded result sets without justification.

## Verification

- Contract matches implementation.
- Validation and authorization tests cover positive and negative cases.
- Migration applies and rolls back cleanly.
- Error responses are stable and safe.
- Relevant tests, lint, type checks, and build pass.
- Security review is done for sensitive changes.

## Output

- Implemented endpoint/data change with tests.
- Updated contract and task evidence.
- Migration and rollback notes.
- Handoff notes for frontend or operations dependencies.
