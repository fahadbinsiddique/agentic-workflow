# Architecture

The framework and the projects it installs into are deliberately separate systems.

| Area | Location | Role |
| --- | --- | --- |
| CLI | `bin/agentic-init` | Parse arguments, dispatch actions, map exits |
| Libraries | `lib/` | Validation, hashing, backup, manifest, render/merge, hooks, integrations, detection, profiles, installer |
| Universal content | `framework/core`, `framework/docs`, `framework/agents`, `framework/skills`, `framework/scripts`, `framework/hooks`, `framework/templates` | Source assets copied or rendered into a target |
| Tool adapters | `adapters/{opencode,claude-code,kilo-code}` | Thin tool-specific frontmatter only |
| Registries | `config/*.json`, `profiles/*.json` | Inventory, optional-tool registry, detection rules, install profiles |
| Tests | `tests/` | Zero-dependency structure and behavior suites |
| Archive placeholder | `docs/archive/` | Empty placeholder; bootstrap history excluded from the public release |

## Flow

1. **Preflight** — validate the target and required installation state. Invalid paths fail before any write.
2. **Plan** — resolve the profile, classify each record as `CREATE`, `REPLACE`, `NOOP`, or `CONFLICT`, and add hook, orphan, and integration actions. Dry-run stops here.
3. **Conflict gate** — any unresolved conflict aborts unless `--force` converts an owned-file conflict into a backed-up replacement. Hard conflicts never pass.
4. **Apply** — back up originals, render templates, expand includes, merge managed blocks, install/restore hooks, write the advisory integration and skill notes, then write `.agentic/manifest.json`.
5. **Verify/rollback** — verify backups by hash; on any failure restore files, directories, hooks, and prior state files.

## Boundaries

- `AGENTS.md` is canonical in the installed project. Adapters only add tool permissions and include markers.
- Canonical specialist bodies live in `framework/agents/`; tool adapters embed the same body through a checked include marker. The duplication is deliberate and validated, not a second source of truth.
- Managed blocks delimit framework-owned content; everything outside them remains user-owned.
- Detection reads evidence only. It never installs a stack, selects a profile, or overrides canonical rules.
- Optional external tools are declaration-only. No download, installation, execution, or hook/rule wiring occurs.
- Every file change is recorded in `.agentic/manifest.json` with destination, SHA-256, owner kind, and mode.
- Backups stay inside `.agentic/backups/` and survive a successful removal.

## Verification model

The zero-dependency runner is `tests/run-tests.sh`. Current evidence is 29 suites / 1,683 assertions / 0 failures, including structure, CLI, merge/install/hooks/rollback, detection, profiles, adapters, update/removal, and P8 edge cases. `bash bin/agentic-init --check` validates the source registries, profiles, include targets, and hook sources. Production readiness: READY.

Platform limitations and untested environments are recorded in [`ENVIRONMENT.md`](ENVIRONMENT.md) and in `framework/docs/KNOWN_ISSUES.md`.
