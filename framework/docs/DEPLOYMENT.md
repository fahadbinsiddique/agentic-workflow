# Deployment and Operations

> **Status:** Draft — hosting, environments, and pipeline are not selected.
> **Owner:** TBD
> **Last updated:** {{INSTALL_DATE}}
> **Source of truth for:** environments, CI/CD, migrations, release, rollback, observability, runbooks.
> **Related:** [`SECURITY.md`](SECURITY.md), [`TESTING.md`](TESTING.md), [`PROJECT_PROFILE.md`](PROJECT_PROFILE.md).

---

## 1. Deployment Principles

1. **Verified artifacts only.** Deploy a build that passed the quality gate.
2. **One path to production.** Local, CI, and production use the same documented process.
3. **Migrations are planned.** Every schema change has a forward and rollback path.
4. **Rollback is designed before release.** Know how to revert code, data, and configuration.
5. **Observability is part of deployment.** Health checks, logs, metrics, and alerts are ready before traffic.
6. **Least privilege.** CI and runtime credentials are scoped and rotated.
7. **No secrets in the repository or build logs.**

---

## 2. Environments

| Environment | Purpose | Data | Access | Status |
| --- | --- | --- | --- | --- |
| Local | Development and fast tests | Synthetic | Developer | TBD |
| CI | Automated verification | Ephemeral/synthetic | Pipeline | Bootstrap |
| Development | Shared integration | Synthetic | Team | TBD |
| Staging | Production-like verification | Synthetic/anonymized | Restricted | TBD |
| Production | Live users | Real | Restricted + audited | TBD |

Rules:

- Staging must be close enough to production to catch deployment issues.
- Production data is not used in lower environments without approval and anonymization.
- Environment-specific configuration is not hard-coded.
- Each environment has separate credentials.

---

## 3. Configuration and Secrets

- Configuration is supplied through environment variables or an approved config service.
- Secrets are stored in the platform's secret manager, never in source.
- `.env.example` documents variable names, not values.
- Validate required configuration at startup and fail clearly.
- Separate secrets by environment.
- Rotate credentials on a defined schedule and after exposure.
- Do not print secrets in logs or CI output.

---

## 4. CI/CD Pipeline

### Current Bootstrap Pipeline

| Stage | Command | Status |
| --- | --- | --- |
| Checkout | `actions/checkout` | Active |
| Documentation validation | `bash scripts/validate-docs.sh` | Active |
| Quality gate | `bash scripts/quality-gate.sh --docs-only` | Active (explicit bootstrap waiver) |

### Target Pipeline

```text
Checkout
  → Install runtime/dependencies
  → Format check
  → Lint
  → Type check
  → Unit + integration tests
  → Build
  → Migration consistency check
  → Security scan / dependency audit
  → Package artifact
  → Deploy to staging
  → Smoke tests
  → Approval
  → Deploy to production
  → Post-deploy verification
```

Rules:

- A failing stage stops the pipeline.
- The same commands run locally and in CI where practical.
- Build artifacts are immutable and traceable to a commit.
- Production deployment requires approval.
- Pipeline changes require review.

After stack selection, add the runtime setup and real commands to `.agent/quality.conf` and `.github/workflows/quality-gates.yml`.

---

## 5. Build and Release

**TBD.** Document:

- Build command and artifact type.
- Versioning scheme.
- Artifact registry.
- Release tagging.
- Changelog generation.
- Environment promotion.
- Release approval owner.

A release should include:

- Version/tag.
- Commit range.
- Changelog entry.
- Migration notes.
- Known issues.
- Rollback plan.
- Verification evidence.

---

## 6. Database Migrations

1. Review the schema change and its compatibility.
2. Write a forward migration and a rollback plan.
3. Test on a copy of realistic data.
4. Check for locks, long-running operations, and data backfills.
5. Deploy in a compatible order (expand → migrate → contract).
6. Verify application health and data integrity.
7. Keep backups and a restore procedure.

Destructive or irreversible migrations require explicit approval under `AGENTS.md`.

---

## 7. Release Strategies

**TBD.** Choose based on requirements:

- Rolling deployment.
- Blue-green deployment.
- Canary release.
- Feature flags.
- Maintenance window.

Document the chosen strategy, health criteria, and rollback trigger.

---

## 8. Rollback

Rollback may involve code, configuration, data, or all three.

Before release, document:

- The exact rollback command or procedure.
- Whether the migration is backward-compatible.
- How to restore data if needed.
- Who can approve and execute rollback.
- How to verify recovery.
- How to communicate status.

Do not assume a code rollback is enough after a destructive migration.

---

## 9. Health Checks and Observability

| Signal | Requirement | Status |
| --- | --- | --- |
| Liveness | Process is running | TBD |
| Readiness | Service can accept traffic | TBD |
| Startup | Dependencies are available | TBD |
| Logs | Structured, correlated, no secrets | TBD |
| Metrics | Request, error, latency, saturation, business metrics | TBD |
| Traces | Critical request paths | TBD |
| Alerts | Actionable thresholds with owners | TBD |
| Dashboards | Service health and key journeys | TBD |

---

## 10. Post-Deploy Verification

- [ ] Health checks pass.
- [ ] Critical user journeys pass.
- [ ] Error rate and latency are normal.
- [ ] Background jobs and queues are processing.
- [ ] Migrations completed and data is consistent.
- [ ] Logs contain no new errors or secrets.
- [ ] Alerts are active.
- [ ] Rollback remains available.

---

## 11. Runbook Template

```markdown
# Runbook — <service/operation>

## Purpose
## Preconditions
## Access requirements
## Steps
1.
2.
3.
## Verification
## Rollback
## Escalation
## Known failure modes
## Last tested
```

Runbooks must be tested, not just written.

---

## 12. Disaster Recovery

**TBD.** Document:

- RPO and RTO.
- Backup frequency and retention.
- Restore procedure and owner.
- Restore test schedule.
- Region or provider failure plan.
- Communication plan.
- Data integrity verification.

---

## 13. Deployment Checklist

- [ ] Task and change are approved.
- [ ] Full quality gate passes.
- [ ] Security scan is clean or accepted.
- [ ] Migrations are tested and reversible.
- [ ] Release notes and changelog are updated.
- [ ] Configuration and secrets are present in the target environment.
- [ ] Health checks and alerts are ready.
- [ ] Rollback plan is documented.
- [ ] Staging verification passed.
- [ ] Production deployment is approved.
- [ ] Post-deploy verification passed.
- [ ] Handoff and incident contacts are updated.

---

## 14. Open Questions

- [ ] What hosting platform and runtime will be used?
- [ ] What are the environment URLs and access rules?
- [ ] What is the release cadence?
- [ ] What is the rollback strategy?
- [ ] What are the RPO/RTO targets?
- [ ] Who approves production deployments?
- [ ] Which observability tools are required?
- [ ] What is the on-call and incident process?
