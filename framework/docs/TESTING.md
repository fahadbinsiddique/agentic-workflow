# Testing and Verification Strategy

> **Status:** Draft — stack and test commands are not selected.
> **Owner:** TBD
> **Last updated:** {{INSTALL_DATE}}
> **Source of truth for:** test levels, coverage expectations, test data, evidence, and release verification.
> **Related:** [`TASKS.md`](TASKS.md), [`SECURITY.md`](SECURITY.md), [`DEPLOYMENT.md`](DEPLOYMENT.md).

---

## 1. Principles

1. **Test behavior, not implementation details.**
2. **Fast feedback first.** Narrow checks before the full suite.
3. **Every bug fix gets a regression test.**
4. **Every acceptance criterion maps to verification.**
5. **Tests are deterministic.** No dependence on time, order, network, or shared mutable state.
6. **Tests are maintainable.** Clear names, minimal setup, explicit assertions.
7. **No false confidence.** Skipped or unconfigured checks are reported, never counted as passes.

---

## 2. Test Levels

| Level | Purpose | Scope | Speed |
| --- | --- | --- | --- |
| Static analysis | Catch syntax, type, lint, and style issues | Source and config | Fast |
| Unit | Verify isolated logic | Functions, classes, pure components | Fast |
| Integration | Verify modules, database, and API boundaries | Multiple components | Medium |
| Contract | Verify frontend/backend and external API contracts | Schemas, requests, responses | Medium |
| End-to-end | Verify user journeys | Running system | Slow |
| Regression | Prevent previously fixed defects from returning | Targeted | Varies |
| Smoke | Verify a deployment is alive | Critical paths | Fast |
| Security | Verify auth, permissions, input handling, secrets | Security-sensitive surfaces | Varies |
| Accessibility | Verify WCAG 2.2 AA behavior | UI | Medium |
| Performance | Verify latency, throughput, and resource use | Critical paths | Slow |

Not every change needs every level. Every change needs the levels that can catch its realistic failure modes.

---

## 3. What Must Be Tested

At minimum:

- Happy path and expected output.
- Validation failures and malformed input.
- Authentication and authorization boundaries.
- Permission-denied and not-found behavior.
- Empty, loading, error, and partial states in the UI.
- Duplicate, concurrent, or retried operations where relevant.
- Database constraints and migration behavior.
- External integration failures and timeouts.
- Boundary values, large inputs, and unicode where relevant.
- Regression tests for every fixed bug.

---

## 4. Coverage Policy (Proposed)

Coverage is a signal, not a goal by itself.

Proposed baseline:

- New and changed critical-path logic must have explicit tests.
- Authentication, authorization, payments, and data-mutation paths require positive and negative tests.
- No decrease in overall coverage without a documented reason.
- A numeric line-coverage gate is `TBD` until the stack and codebase exist.
- Generated code, migrations, and configuration may be excluded with justification.

**Do not** write meaningless tests to raise a number.

---

## 5. Test Organization and Naming

Adapt to the selected stack, but keep these rules:

- Tests live near the code they test or in a clearly documented test tree.
- Test names describe behavior and expected outcome.
- One logical assertion group per test where practical.
- Use factories/fixtures for data, not copy-pasted setup.
- Tests must not depend on execution order.
- Shared test utilities are documented and tested.
- Tests do not call real production services.

Suggested naming:

```text
<unit-under-test>_<scenario>_<expected-result>
```

Example: `registration_with_duplicate_email_returns_conflict`.

---

## 6. Test Data

- Use synthetic data. Never copy production personal data.
- Use deterministic fixtures with explicit values.
- Clean up or isolate data between tests.
- Do not depend on a shared mutable database unless the suite is designed for it.
- Seed data is versioned and documented.
- Sensitive fields in fixtures are fake.

---

## 7. Mocking and External Services

- Mock at the boundary you do not control.
- Do not mock the behavior under test.
- Contract tests should validate the real shape of external interfaces.
- Network calls in unit tests are forbidden.
- Integration tests may use local containers or dedicated test services.
- Record the version of external contracts used by mocks.

---

## 8. Test Environments

| Environment | Purpose | Data | Status |
| --- | --- | --- | --- |
| Local | Fast development loop | Synthetic | TBD |
| CI | Automated verification | Synthetic/ephemeral | Bootstrap |
| Staging | Production-like verification | Synthetic or anonymized | TBD |
| Production | Smoke and monitoring only | Real | TBD |

No destructive test may run against production.

---

## 9. Commands

The source of truth is `.agent/quality.conf`.

| Check | Command | Status |
| --- | --- | --- |
| Documentation validation | `bash scripts/validate-docs.sh` | Active |
| Documentation-only gate | `bash scripts/quality-gate.sh --docs-only` | Active — explicit bootstrap waiver |
| Fast gate | `bash scripts/quality-gate.sh --fast` | After stack selection |
| Full gate | `bash scripts/quality-gate.sh --full` | After stack selection; currently `INCOMPLETE` |
| Unit tests | TBD | Not configured |
| Integration tests | TBD | Not configured |
| End-to-end tests | TBD | Not configured |
| Security scan | TBD | Not configured |
| Accessibility checks | TBD | Not configured |
| Performance checks | TBD | Not configured |

`INCOMPLETE` (exit 2) means documentation passed but no application check is configured. It is not a pass.

`--fast` runs documentation, formatting, and lint only. Tests, type checks, build, migrations, and security scans belong to `--full` and CI.

Update this table and `PROJECT_PROFILE.md` when commands are configured.

---

## 10. CI Verification

CI must:

- Run on pull requests and the main branch.
- Use the same commands as local hooks where practical.
- Fail on test, lint, type, build, migration, or security errors.
- Publish enough output to diagnose failures.
- Avoid secrets in logs.
- Pin action and tool versions where practical.
- Run on a clean checkout, not a developer's local state.

See [`DEPLOYMENT.md`](DEPLOYMENT.md) for the pipeline stages.

---

## 11. Flaky Tests

A flaky test is a defect.

1. Record the failure and environment.
2. Reproduce and identify the source of nondeterminism.
3. Fix the root cause.
4. If quarantine is unavoidable, document the reason, owner, and expiry date.
5. Never silently skip a flaky test.

---

## 12. Bug Fix Protocol

1. Reproduce with a failing test or a documented manual reproduction.
2. Confirm the failure is caused by the suspected defect.
3. Apply the smallest fix.
4. Re-run the reproduction.
5. Run the relevant regression suite.
6. Keep the regression test.
7. Record evidence in the task.

---

## 13. Verification Evidence

Every task must record:

```text
Command: <exact command>
Environment: <local/CI/staging>
Result: <PASS/FAIL + summary>
Artifacts: <report path, screenshot, log>
```

For failures:

```text
Command: <exact command>
Result: FAIL
Cause: <root cause or current hypothesis>
Impact: <what is not verified>
Next action: <fix or escalation>
```

---

## 14. Manual QA Checklist

Use when automation cannot cover the behavior:

- [ ] The acceptance criteria were exercised manually.
- [ ] Empty, loading, error, and success states were checked.
- [ ] Keyboard navigation and focus behavior were checked.
- [ ] Responsive behavior was checked at supported widths.
- [ ] Permission boundaries were checked with different roles.
- [ ] Error messages are specific and do not leak internals.
- [ ] No console errors or failed network requests.
- [ ] The change works with realistic data.
- [ ] The rollback path was considered.

---

## 15. Security, Accessibility, and Performance Testing

### Security

- Authentication and authorization tests for every protected path.
- Input validation and injection tests.
- Secret scanning and dependency audit.
- Rate-limit and abuse tests where applicable.
- See [`SECURITY.md`](SECURITY.md).

### Accessibility

- Automated checks in CI.
- Manual keyboard and screen-reader checks for critical flows.
- Contrast, zoom, and reduced-motion checks.
- See [`UI_UX.md`](UI_UX.md).

### Performance

- Define budgets for critical pages and APIs.
- Measure before optimizing.
- Test realistic data volumes.
- Watch for N+1 queries, unnecessary payloads, and blocking work.

---

## 16. Release Verification

Before a release:

- [ ] Full quality gate passes.
- [ ] Security scan is clean or accepted.
- [ ] Migration and rollback were tested.
- [ ] Critical user journeys pass in staging.
- [ ] Monitoring and alerts are ready.
- [ ] The changelog and known issues are updated.
- [ ] The release owner approves deployment.

---

## 17. Open Questions

- [ ] Which test frameworks will be used?
- [ ] What coverage threshold, if any, should block merges?
- [ ] Which environments are required?
- [ ] Which external integrations need contract tests?
- [ ] What are the performance budgets?
- [ ] Who owns QA sign-off?
