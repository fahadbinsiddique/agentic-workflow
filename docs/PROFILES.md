# Installation Profiles

Profiles are explicit, versioned manifests under `profiles/*.json`. They are the install-time source of truth; `config/manifest.json` is the full inventory and is cross-validated against every profile by `--check`.

| Profile | Selector | Files | Contents |
| --- | --- | --- | --- |
| `minimal` | `--minimal` | 5 | Canonical `AGENTS.md`, tasks, project profile, handoff template, quality configuration |
| `core` (default) | `--core` | 44 | Minimal set plus universal docs, skills, scripts, and all eight canonical specialist bodies |
| `full` | `--full` | 80 | Core plus all eight agent bodies and generated adapters for OpenCode, Claude Code, and Kilo Code |
| `enterprise` | `--enterprise` | 83 | Full plus CI workflow templates |

Profiles are cumulative: `minimal ⊂ core ⊂ full ⊂ enterprise`. A higher profile contains every destination from the preceding one.

## Switching

```bash
bash bin/agentic-init --update --profile full /path/to/project
bash bin/agentic-init --update --profile minimal /path/to/project
```

An update without `--profile` keeps the recorded profile. Moving to a smaller profile reconciles records the new profile no longer owns:

- `owned` orphans are backed up and removed. A modified owned orphan is a soft conflict that requires `--force`.
- `managed` orphans have their managed block stripped while user content outside the markers is preserved. They are not hash-gated.
- Unsafe paths, symlinked parents/files, directory records, and malformed records are hard conflicts that `--force` cannot bypass.
- Orphan actions are printed as `ORPHAN_REMOVE` and `ORPHAN_STRIP` in both dry-run and real plans.

## Rules

- Detection is read-only and never selects a profile. Missing facts stay `TBD`.
- Each profile's `adapters` array is metadata that `--check` validates against the profile entries, so it cannot silently list tool adapters the profile does not install.
- `core` installs the eight canonical bodies under `framework/agents/`; `full` and `enterprise` add thin tool adapters that reference those bodies. The expanded adapter content is intentionally the same body text, never a second source of truth.
- Unknown, empty, or inconsistent profile manifests fail validation with exit `6` or usage with exit `2`.
- `framework/scripts/validate-docs.sh` derives its required file list from the installed manifest, so it validates exactly the selected profile.
- `framework/scripts/install-hooks.sh` embeds hook bodies and follows the same chaining contract; it works in every profile without a separate hooks directory.
