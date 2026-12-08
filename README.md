# Agentic Init — Universal Agentic Engineering Framework

One command installs a versioned, manifest-driven, idempotent engineering framework into an existing project directory, whether newly created or established:

```text
agentic-init .
```

> **Status: v0.1.0 — initial public release.** The manifest-driven installer has explicit profiles, read-only detection, generated tool adapters, a hardened update/uninstall lifecycle, expanded edge-case tests, and portability evidence on the verified Linux host. Install, update, remove, dry-run, conflict handling, managed blocks, backups/rollback, idempotent re-runs, Git hook chaining, profile-aware copied scripts, safe include expansion, stack/workspace evidence detection, and profile-change orphan reconciliation are implemented. Optional external tools are declaration-only and are never auto-installed or executed.

## Two Separated Systems

| System | Location | Purpose |
| --- | --- | --- |
| Framework source | This repository | Master templates, skills, agents, adapters, profiles, installer logic, tests |
| Target installation | Any other project root | Receives selected components through `agentic-init` |

## Layout

```text
bin/          CLI entry point
lib/          installer, profiles, manifest, render, merge, hooks, integrations, backup, validator
framework/    universal core, docs, agents, skills, scripts, hooks, templates
adapters/     Claude Code, OpenCode, Kilo Code wiring only
profiles/     explicit schema-1 manifests: minimal, core (default), full, enterprise
config/       source manifest, detection rules, and declaration-only integration registry
tests/        zero-dependency structure, merge, install, hook, rollback, detection, profile, and adapter suites
docs/         framework architecture and CLI documentation
```

## Design Contract

- `AGENTS.md` is canonical in every installed project; tool adapters only add wiring and permissions.
- No existing user file is silently overwritten. Conflicts produce a plan, a backup, and an explicit decision.
- Every install is recorded in `.agentic/manifest.json` with file hashes, profile, skills, integrations, hooks, and version.
- Profile manifests are the install-time source of truth; the source inventory is cross-checked by `--check`.
- Missing facts stay `TBD`; the installer never invents a stack or product requirement.
- `--force` still backs up; it never bypasses safety checks.

## Public documentation

- [Installation](docs/INSTALL.md)
- [CLI reference](docs/CLI.md)
- [Profiles](docs/PROFILES.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Environment and portability](docs/ENVIRONMENT.md)
- [Release readiness](docs/RELEASE_READINESS.md)

## Installation via npm (local)

```bash
npm pack
npm install -g ./agentic-engineering-framework-*.tgz
agentic-init --help
```

Or install into a project without global install:

```bash
npm install ./agentic-engineering-framework-*.tgz
./node_modules/.bin/agentic-init .
```

## Current next steps

`v0.1.0` is the initial public release from the verified Linux host. npm packaging and symlink-safe `bin` resolution are verified locally. macOS, WSL, Windows, static-analysis tooling, and live adapter enforcement are **not** covered; these limits are tracked in `framework/docs/KNOWN_ISSUES.md`. Optional external tools remain declaration-only (FKI-011).

## License

MIT — see [LICENSE](LICENSE).
