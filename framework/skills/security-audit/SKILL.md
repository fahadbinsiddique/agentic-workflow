---
name: Security Audit
description: Use when auditing authentication, authorization, input handling, secrets, dependencies, file uploads, or deployment security, or before a security-sensitive release.
---

# Security Audit

## Purpose

Identify security and privacy risks with evidence, rank them by severity, and recommend concrete remediation. The audit is read-only.

## Activation Conditions

Use this skill when:

- A change touches authentication, authorization, payments, personal data, uploads, admin tools, migrations, CI/CD, or secrets.
- A release includes security-sensitive changes.
- The user requests a security review.
- A dependency or infrastructure change expands the attack surface.

## Required Reading

- `AGENTS.md`
- `docs/SECURITY.md`
- `docs/SCHEMA_API.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/DEPLOYMENT.md`
- Relevant source, configuration, dependency manifests, and tests

## Workflow

1. **Define scope.** Identify assets, actors, trust boundaries, and the change under review.
2. **Map threats.** Use STRIDE or an equivalent model; include abuse cases.
3. **Review authentication.** Credential storage, sessions/tokens, MFA, recovery, logout, and brute-force protection.
4. **Review authorization.** Deny-by-default, server-side enforcement, tenancy, ownership, admin paths, and IDOR.
5. **Review input/output.** Validation, normalization, parameterized queries, encoding, file uploads, SSRF, and injection.
6. **Review secrets.** Source, logs, client bundles, CI, environment separation, rotation, and exposure response.
7. **Review dependencies.** Known vulnerabilities, maintenance, licenses, integrity, and supply-chain risk.
8. **Review configuration.** Headers, CORS, cookies, TLS, debug mode, error leakage, and least privilege.
9. **Review logging and monitoring.** Security events, sensitive-data redaction, alerts, and auditability.
10. **Report.** Provide severity, evidence, impact, remediation, and retest criteria.

## Constraints

- Read-only. Do not exploit production systems or access real user data.
- Do not run destructive scanners against production.
- Redact secrets and personal data from reports.
- Do not accept "not exploitable" without evidence.
- Do not make security-policy changes; recommend them for approval.
- Do not install unapproved tools; use existing scanners or ask.

## Verification

- Findings cite code, configuration, or command output.
- Severity reflects realistic impact and exploitability.
- Remediation is specific and testable.
- Critical/high findings are resolved or explicitly accepted by the owner.
- A retest is defined for every fix.

## Output

Use `.agent/templates/report.md`. Include:

- Scope, assets, and trust boundaries.
- Findings by severity.
- Evidence and impact.
- Remediation and retest plan.
- Accepted risks with owner and expiry.
- Follow-up tasks.
