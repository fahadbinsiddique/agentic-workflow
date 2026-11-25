# Release Readiness

**Status: v0.1.0 — initial public release.** The evidence below was recorded before the release commit; this document claims no coverage beyond the verified Linux host.

## Verified

| Check | Result |
| --- | --- |
| `bash bin/agentic-init --check` | PASS — framework integrity, three registries, all four profiles, include targets, hook sources |
| `bash tests/run-tests.sh` | PASS — 22 suites, 719 assertions, 0 failures |
| Full suite in a minimal deterministic environment | PASS — empty environment, `/usr/bin:/bin` `PATH`, `LC_ALL=C`, `LANG=C` |
| Structural/leak gate | PASS — 11 checks, 0 failures; no bootstrap identity in installation assets |
| Edge-case suites | PASS — hybrid stacks, existing hooks/workflows/agent files, invalid paths, all profile switches, update/rollback/orphans, declaration-only tools |
| Independent reviews | VERIFIED for each phase after findings were fixed with regressions |
| License | MIT — `LICENSE` present |
| Git remote | `https://github.com/fahadbinsiddique/agentic-engineering-framework.git`; release branch `main`, tag `v0.1.0` |

## Known limits

- Release version is `0.1.0`. `1.0.0` is deferred until broader platform evidence exists (FKI-013).
- macOS, WSL, Windows, and non-GNU userlands have not been run; see [`ENVIRONMENT.md`](ENVIRONMENT.md) and FKI-013.
- `shellcheck` and `bats` are not configured; the zero-dependency runner is authoritative (FKI-008).
- Optional external tools remain declaration-only and require manual review/installation by users (FKI-011).
- Generated adapter permissions are advisory; live enforcement inside Claude Code and Kilo Code sessions remains a manual target-environment check.
- No CI pipeline change, deployment, production access, or secret rotation was performed.

## Remaining owner actions

1. Run the full suite on additional platforms before claiming support for them (FKI-013).
2. Add `shellcheck`/`bats` or CI tooling only with owner approval (FKI-008).
3. Keep external tool wiring opt-in and declaration-only unless explicitly approved (FKI-011).

## Release contents

Source framework, README, MIT `LICENSE`, public documentation in `docs/`, four profile manifests, registries, adapters, and zero-dependency test suites. Bootstrap-era audit history is excluded; `docs/archive/` and `.github/workflows/` retain only `.gitkeep` placeholders so structure checks pass after a clone.
