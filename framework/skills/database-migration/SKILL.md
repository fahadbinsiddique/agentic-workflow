---
name: Database Migration
description: Use when changing database schema, constraints, indexes, or data, or when planning a backfill, destructive migration, or rollback.
---

# Database Migration

## Purpose

Change database structure or data safely, with compatibility, verification, and a rollback path.

## Activation Conditions

Use this skill when the task involves:

- Creating or altering tables, columns, constraints, or indexes.
- Backfilling or transforming data.
- Renaming or removing fields.
- Changing relationships, tenancy, or retention.
- Planning a migration in a production-like environment.

## Required Reading

- `AGENTS.md`
- `docs/SCHEMA_API.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/SECURITY.md`
- `docs/DEPLOYMENT.md`
- `docs/TESTING.md`
- Existing migrations, models, and data-access code

## Workflow

1. **Classify the change.** Additive, backward-compatible, destructive, or data-transforming.
2. **Analyze impact.** Identify affected tables, code paths, queries, indexes, locks, and consumers.
3. **Design the sequence.** Prefer expand → migrate → contract for breaking changes.
4. **Write the migration.** Keep it deterministic, idempotent where appropriate, and reversible when possible.
5. **Plan data movement.** Batch large backfills; avoid long transactions and table locks.
6. **Test on a copy.** Use realistic data volumes; measure duration and lock behavior.
7. **Verify rollback.** Test code rollback and data recovery separately.
8. **Deploy in order.** Migrate before or after code only if the compatibility analysis supports it.
9. **Verify integrity.** Check row counts, constraints, indexes, and application behavior.
10. **Document.** Update `SCHEMA_API.md`, migration notes, task evidence, and the deployment runbook.

## Constraints

- No direct production schema edits.
- Destructive or irreversible changes require explicit approval under `AGENTS.md`.
- No migration that breaks the previous application version during a rolling deploy without a staged plan.
- No unbounded backfill or long lock without a measured mitigation.
- No secrets or production data in fixtures, logs, or reports.
- Never assume a code rollback restores data.

## Verification

- Migration applies cleanly on an empty database and a realistic copy.
- Rollback or restore procedure is tested.
- Application tests pass before and after the migration.
- Constraints, indexes, and data integrity are verified.
- Deployment order and compatibility are documented.

## Output

- Migration files and any data scripts.
- Test and rollback evidence.
- Updated schema contract and deployment notes.
- Follow-up task for cleanup/contraction if the change is staged.
