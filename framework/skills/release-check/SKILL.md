---
name: Release Check
description: Use when preparing a release or deployment, verifying the build, tests, migrations, security, rollback, changelog, and post-deploy health.
---

# Release Check

## Purpose

Verify that a release is complete, deployable, observable, and reversible before it reaches users.

## Activation Conditions

Use this skill when:

- Preparing a versioned release.
- Deploying to staging or production.
- Promoting a build between environments.
- Performing a hotfix or rollback.
- Running a pre-release readiness review.

## Required Reading

- `AGENTS.md`
- `docs/DEPLOYMENT.md`
- `docs/TESTING.md`
- `docs/SECURITY.md`
- `docs/TASKS.md`
- `docs/CHANGELOG.md`
- `docs/KNOWN_ISSUES.md`
- `docs/PROJECT_PROFILE.md`
- The release task and migration notes

## Workflow

1. **Confirm scope.** Identify the version, commit range, included tasks, and excluded work.
2. **Verify the full gate.** Run `bash scripts/quality-gate.sh --full`; record actual results.
3. **Review security.** Confirm scans, dependency status, secret handling, and security-sensitive changes.
4. **Review migrations.** Confirm apply/rollback testing, compatibility, duration, and data integrity.
5. **Review the changelog.** Ensure user-visible changes and known issues are recorded.
6. **Verify staging.** Deploy to staging and run smoke/critical-journey checks.
7. **Confirm observability.** Health checks, logs, metrics, alerts, and dashboards are ready.
8. **Confirm rollback.** The code, configuration, and data rollback path is documented and available.
9. **Obtain approval.** Production deployment requires explicit approval under `AGENTS.md`.
10. **Deploy and verify.** Run post-deploy checks; monitor errors, latency, jobs, and data integrity.
11. **Record evidence.** Update the release report, task, changelog, and handoff.

## Constraints

- No production deployment without explicit approval.
- No release with unresolved blocker/high issues unless accepted in writing.
- No skipped or failing required checks presented as passes.
- No secrets in logs, artifacts, or release notes.
- No destructive migration without a tested recovery path.
- Do not deploy from an uncommitted or untraceable build.

## Verification

- Full gate passes with evidence.
- Artifact is traceable to a commit/version.
- Staging smoke tests pass.
- Migrations and rollback are tested.
- Monitoring and alerts are active.
- Post-deploy checks pass.
- Rollback remains available until the release is stable.

## Output

- Release checklist and evidence report in `.agent/reports/`.
- Updated changelog, task status, known issues, and handoff.
- Rollback confirmation.
- Follow-up tasks for any accepted risk or deferred fix.
