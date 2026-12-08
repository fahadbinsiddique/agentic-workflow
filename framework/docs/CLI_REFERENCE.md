# CLI Reference — agentic-init

The CLI is Bash-first and has no mandatory Node.js or Python dependency. It reads the root `VERSION` file and loads its behavior from `lib/`.

> **Build state:** P9 manifest-driven installer with explicit installation profiles, read-only detection, generated tool adapters, a hardened update/uninstall lifecycle, expanded edge-case coverage, and portability verification on the available Linux host. Install, update, remove, dry-run, conflict handling, managed-block merging, backups/rollback, idempotent re-runs, Git hook chaining, profile-aware copied scripts, safe include expansion, stack/workspace evidence detection, and profile-change orphan reconciliation are implemented. Optional external tools are declaration-only and are never installed or executed by this CLI.

## Invocation

```bash
agentic-init [TARGET] [OPTIONS]
```

`TARGET` defaults to `.`. It must already exist as a readable, writable directory. `--target PATH` is an equivalent explicit form. Flags may appear before or after the target.

Exactly one action flag is allowed. Combining `--check`, `--status`, `--detect`, `--list-integrations`, `--list-skills`, `--activate-skills`, `--update`, `--remove`, and `--recover` (or adding an install modifier to an inspection action or to `--recover`) is a usage error, regardless of flag order. Missing option values, empty or whitespace-only targets, duplicate targets, and unknown flag-like arguments are usage errors before any filesystem action.

`--help` and `--version` short-circuit during parsing and ignore flags that follow them; arguments before them are still parsed, but post-parse checks such as profile resolution do not run.

## Commands

| Form | Behavior |
| --- | --- |
| `--help`, `-h` | Print usage and exit `0`. |
| `--version`, `-V` | Print `agentic-init <version>` and exit `0`. |
| `--check` | Validate the framework source tree, three JSON registries, all four profile manifests, manifest entries, adapter include targets, and hook sources; exit `0` or `6`. |
| `--status [TARGET]` | Read `.agentic/manifest.json` and report version, profile, and file/hook/integration/skill counts; exit `0` or `4`. |
| `--detect [TARGET]` | Report read-only ecosystem evidence, confidence levels, and workspace layout; exit `0`, `2`, `4`, or `6`. Never selects a stack or writes to the target. |
| `--list-integrations` | List optional external skills/tools with runtime, applicability, and manual command; exit `0`. Never installs anything. |
| `--list-skills` | List available skills and selection usage; exit `0`. |
| `--activate-skills [TARGET]` | Interactive skill enable/disable/skip funnel. Requires a valid target before either path. Non-interactive fallback lists skills and exits `0` without writing. |
| `agentic-init TARGET` | Install the selected profile. Exit `0`, `4`, `5`, or `6`. |
| `--dry-run` | Build and print the full plan without writing. Exit `0`, `5`, or `6`. |
| `--update` | Refresh an installation. Requires a valid manifest. Uses the recorded profile unless one is given explicitly. Reconciles records that the selected profile no longer owns. |
| `--remove` | Plan, back up, and remove every recorded file; strip managed blocks, restore chained hooks, and back up the installed manifest and integration note. Dry-run reports the same plan. |
| `--recover` | Reverse an interrupted apply from `.agentic/TRANSACTION`, or clear a committed journal when the manifest digest matches. Install/update/remove refuse to run while a transaction is pending. |

## Options

| Option | Effect |
| --- | --- |
| `--target PATH` | Operate on `PATH`; equivalent to the positional `TARGET`. |
| `--core` | Core profile (default). |
| `--minimal` | Minimal profile. |
| `--full` | Full profile. |
| `--enterprise` | Enterprise profile. |
| `--profile NAME` | Select a profile by name from `profiles/NAME.json`. Unknown names are usage errors. |
| `--dry-run` | Print plan, conflicts, and summary; write nothing. For update/remove this is the same plan that a real run would apply. |
| `--force` | Back up and replace conflicting owned files and reconcile modified orphans. Managed files are still merged; unsafe, symlinked, or malformed records are hard conflicts that `--force` never bypasses. |
| `--with ID` | Opt in to an external integration. Repeatable. Records a declaration and an advisory note only. |
| `--skills ID1,ID2...` | Select specific skills to install. Repeatable; empty IDs and duplicates are usage errors. |
| `--detect-depth N` | With `--detect`, scan workspaces up to depth `N` (default `4`). A positive integer; any other action rejects it as a usage error. |
| `--clear-integrations` | Remove all recorded integration declarations and the advisory note. Cannot be combined with `--with`. |
| `--no-hooks` | Skip Git hook installation/chaining. On update, existing hook records are carried forward so a later removal can still clean up; hook files are not refreshed. |
| `--` | Treat all remaining arguments as the target path. |

Integration declarations are sticky: an update without `--with` keeps previously declared IDs. Use `--clear-integrations` to remove them explicitly.

Skill declarations are sticky in the same way. `--list-skills` prints the available skills and selection usage; `--skills` filters the installed set; `--activate-skills` opens the interactive enable/disable/skip funnel on a valid target. The non-interactive fallback only lists skills and never writes. The funnel records `enabled` state in the installed manifest and writes the advisory `.agentic/SKILLS.md`; it never suggests or installs external tools. External integrations are a separate `--with` declaration written to `.agentic/INTEGRATIONS.md`. A profile downgrade drops carried skills that the new profile does not install; an explicit `--skills` request for such a skill is a validation error.

## Exit codes

| Code | Name | Meaning |
| --- | --- | --- |
| `0` | OK | Command completed successfully. |
| `1` | ERROR | General error, including a failed apply that was rolled back. |
| `2` | USAGE | Unknown option, bad profile or integration, missing option value, empty/whitespace target, conflicting flags, or multiple targets. |
| `3` | NOT IMPLEMENTED | Reserved for mutually deferred actions; not used by P6. |
| `4` | PREFLIGHT | Target path missing, not a directory, not writable, or a required installation state is absent. `--detect` also uses `4` for an invalid target. |
| `5` | CONFLICT | Unresolved file/hook conflict. No conflicting write is performed. |
| `6` | VALIDATION | Framework integrity, installed-manifest validation, or malformed managed-block validation failed. |

## Crash safety and recovery

An install writes `.agentic/TRANSACTION` before its first target mutation. The journal records backup paths, planned creates/replaces with expected hashes, state-file backups with expected hashes, orphan-strip hashes, hook sources, and whether framework state existed beforehand. SIGKILL is not trapped; a killed process leaves the journal behind. `--status` then reports `interrupted transaction detected`, and install/update/remove exit `6` until recovery.

`--recover` validates every journal field before acting. Relative paths are rejected if they traverse upward, are absolute, pass through a symlink, or point into `.agentic`; backup paths must be under the journal's `.agentic/backups/<id>` directory; hook names must be plain basenames; and hash fields must be 64-character SHA-256 digests. Validation failure exits `6` and leaves the journal untouched, so no record is partially applied. After validation, recovery restores matching files from backup, removes created files whose hashes still match the plan, preserves files with changed hashes and warns, removes state that the interrupted apply created, and deletes the journal. State documents and `ORPHAN_STRIP` records store the hash of the generated result; a post-interruption edit no longer matches and is preserved instead of overwritten or deleted.

The manifest is committed by a same-filesystem rename after its digest is written to the journal. Recovery compares that digest to the installed manifest: a match proves the commit completed and the install is kept; a mismatch means rollback. A journal marked committed with a mismatched digest is a hard validation error, not an automatic rollback.

## Project detection (read-only)

`--detect` reads `config/detection.json` and reports evidence, not decisions. It never installs a runtime, downloads a tool, writes to the target, or changes profile selection. Missing facts remain `TBD`.

- Ecosystem rules match basename globs such as `package.json`, `pyproject.toml`, `*.csproj`, and `Dockerfile`. Explicit stack IDs include `node`, `python`, `php`, `go`, `rust`, `ruby`, `dotnet`, `jvm`, `infra`, `scripts`, `nextjs`, `react`, `django`, `drf`, `fastapi`, `express`, `postgres`, and `redis`.
- A signal may carry a weight (`:3` for a strong file, default `1`). Aggregate scores map to `high` (`>= 3`), `medium` (`>= 2`), `low` (`>= 1`), or `unknown` (`0`).
- Content hints use `file[word]`, for example `package.json[workspaces]` and `Cargo.toml[workspace]`. Matching is structural: JSON keys, TOML tables, and dependency lines. Prose that merely contains the word is not evidence.
- Workspace confidence is the strongest rule score in that directory, not a sum. Collocated weak evidence stays at its true confidence.
- Symlinked files and directories are not followed. An accepted symlinked target root is canonicalized with `cd -P`, so the report prints the real path and uses identical evidence paths.
- A root-level marker such as `pnpm-workspace.yaml`, `turbo.json`, `go.work`, `Cargo.toml[workspace]`, or `package.json[workspaces]` identifies a monorepo. Nested directories with their own evidence are reported as workspaces; nested children of a reported workspace are not double-counted.
- Two nested roots without a root marker are reported as a medium-confidence monorepo. One root without a marker is a single project.
- `.git`, `node_modules`, `.agentic`, `vendor`, build output, virtual environments, and other generated directories are pruned.
- Scan depth defaults to `4`. `--detect-depth N` or `AI_DETECT_MAX_DEPTH` changes it. The report always prints the depth and marks the scan as truncated when non-ignored directories exist just below the limit.
- Display paths encode `|` as `%7C` and `,` as `%2C` so the internal pipe/comma record format cannot be broken by unusual filenames.
- `config/detection.json` must contain at least one rule and one workspace marker; `--check` exits `6` if either set is empty.

Detection output is advisory. Installation profiles are explicit manifests; detection never selects a profile, installs a tool, or overrides `AGENTS.md`, task state, or quality gates.

## Installation profiles

Profiles are declared in `profiles/{minimal,core,full,enterprise}.json`. `core` is the default. Each schema-1 manifest records `id`, `label`, `description`, `adapters`, and an `entries` array of `src|dst|kind|render` records.

- Profile manifests are authoritative for install selection. `ai_manifest_entries` reads the selected profile, not a hard-coded profile table.
- Each manifest's `adapters` array is validated against its entries: it must list exactly the `adapters/<tool>/` source trees present, and may be empty only when the profile installs no adapters.
- `config/manifest.json` remains the complete file inventory. `--check` cross-checks both directions: every inventoried entry assigned to a profile is present, and no profile entry is unassigned or inconsistent.
- Profiles are cumulative: `minimal ⊂ core ⊂ full ⊂ enterprise`. A later profile must contain every destination from the preceding one.
- Flags (`--minimal`, `--core`, `--full`, `--enterprise`) and `--profile NAME` resolve through the registry. Unknown or empty manifests are validation/usage failures.
- `framework/scripts/validate-docs.sh` reads `.agentic/manifest.json` in the installed target, so it validates exactly the installed file set instead of assuming the bootstrap layout.
- `framework/scripts/install-hooks.sh` embeds the hook bodies and uses the same managed chaining contract as the installer; symlinks are skipped and existing hooks are preserved.

## Skills

`core`, `full`, and `enterprise` install nine advisory skills under `.agents/skills/<id>/SKILL.md`. `--list-skills` prints the canonical IDs and selection usage; `--skills ID1,ID2...` installs a subset. A selected ID that the chosen profile does not install is a validation error (`6`), never a phantom manifest entry.

`--activate-skills` opens an enable/disable/skip funnel for skills that are both recorded in the installed manifest and present as regular, non-symlinked `SKILL.md` files. It writes `.agentic/SKILLS.md` and updates each `enabled` state in the installed manifest immediately. The advisory file describes installed skills only; external tools are never suggested, downloaded, installed, executed, or wired by the skill path. Use `--with ID` and `.agentic/INTEGRATIONS.md` for declaration-only external integrations. Removal backs up and removes `.agentic/SKILLS.md`.

## Tool adapters

Portable agent bodies live in `framework/agents/`. Tool-specific frontmatter lives in `adapters/{opencode,claude-code,kilo-code}/agents/`. Each adapter contains a single marker of the form `<!-- agentic-init:include framework/agents/<role>.md -->`; the installer replaces that line with the portable body at install time.

- Eight roles are available: `architect`, `backend-engineer`, `devops-engineer`, `frontend-engineer`, `qa-engineer`, `researcher`, `reviewer`, and `security-auditor`.
- `full` and `enterprise` install adapters to `.opencode/agents/`, `.claude/agents/`, and `.kilo/agents/`. `core` installs the eight canonical bodies under `framework/agents/` but no tool adapters; `minimal` installs neither. The canonical bodies and expanded adapter bodies are intentionally the same content: adapters add only tool frontmatter and a source include marker that `--check` and the copied validator keep aligned.
- Include targets must be safe relative paths under the framework source root, existing regular non-symlink files with no symlink in any path component, and must not contain another include marker. Nested includes are rejected rather than expanded.
- `--check` validates every adapter include target before installation. A missing, unsafe, symlinked, or nested target exits `6`.
- The copied `scripts/validate-docs.sh` checks installed Claude Code and Kilo Code frontmatter and rejects unresolved include markers in any installed Markdown file.
- Adapter formats come from documented tool contracts; `agentic-init` never downloads, installs, executes, or enables those tools. Generated permissions are advisory guardrails, not a sandbox.

## Install state and plan

- State lives in `.agentic/manifest.json` (schema `1`). Records are canonical one-per-line JSON so Bash can read them without `jq` or Python.
- Each file record stores destination, SHA-256, owner kind (`managed` or `owned`), and mode.
- `managed` destinations contain `<!-- agentic-init:begin -->` / `<!-- agentic-init:end -->` markers. Content outside the block is user-owned and is preserved byte-for-byte.
- `owned` destinations are replaced only when the current hash matches the manifest, when the destination does not exist, or when `--force` is given.
- A plan classifies every entry as `CREATE`, `REPLACE`, `NOOP`, or `CONFLICT`. Any conflict aborts the whole install unless `--force` converts an owned-file conflict into a backed-up replacement.
- `CREATE`/`REPLACE` writes are preceded by parent-directory containment checks. Symlinks in destination paths are conflicts, never write targets.

## Update and removal

- Installed-manifest validation runs before update or removal reads any record; an invalid manifest exits `6` without writing.
- `--update` with an explicit smaller profile reconciles every recorded file that the new profile no longer owns. `owned` orphans are backed up and removed; `managed` orphans are backed up and stripped, preserving user-owned content outside the markers.
- Orphan actions appear as `ORPHAN_REMOVE` and `ORPHAN_STRIP` in the plan and summary. A modified `owned` orphan is a soft conflict that `--force` may back up and replace; modified `managed` orphans are stripped without a hash gate because the strip preserves user content outside the markers.
- Every component of a recorded path is checked, not only the final file. Symlinked parents, symlinked records, directory records, and unsafe paths are `CONFLICT_HARD` and abort even with `--force`.
- Removing an installation builds one read-only plan used by both `--remove --dry-run` and `--remove`. Dry-run reports `REMOVE_FILE`, `STRIP_FILE`, hook actions, and conflicts, then exits `0` or `5` without touching the target.
- Removal backs up `.agentic/manifest.json`, `.agentic/INTEGRATIONS.md`, and `.agentic/SKILLS.md` alongside recorded files and hooks. If a late write fails, rollback restores all of them.
- A target that retains only `.agentic/backups/` after a successful removal is reported as `not-installed`, not as an unknown installation state.
- Symlinked hooks are skipped, not followed or replaced, during both install and removal; they remain user-owned.

## Backup and rollback

- Before each replacement, the original file is copied to `.agentic/backups/<timestamp>-<pid>/<relative-path>` and verified by SHA-256.
- If any write, hook step, advisory document update, or manifest write fails, all recorded writes are reversed: backups restored, created files/directories removed, hooks restored, and a non-pre-existing manifest deleted. Copies in the newly created backup directory are removed after restoration; pre-existing backup histories are kept.
- Removal performs a full conflict preflight before any write, backs up every recorded file, hook, and state file (`.agentic/manifest.json`, `.agentic/INTEGRATIONS.md`, `.agentic/SKILLS.md`), then removes owned files and strips managed blocks. Backups are retained after a successful removal and are used to restore state if a late write fails.

## Idempotency

- Re-running with no source or target changes produces only `NOOP` file actions, creates no backup, and does not rewrite an identical manifest.
- `install_date` and `installed_at` are preserved from the existing manifest on re-run; rendered templates therefore stay stable.
- Repeated hook installation detects the managed wrapper and an unchanged framework hook copy, and reports no hook change.

## Git hooks

- On a Git work tree, `pre-commit` and `pre-push` are installed from `framework/hooks/`.
- An existing different hook is never overwritten. It is copied to `<hook>.agentic-init-user`, copied into the backup directory, and a managed wrapper runs the user hook first and the framework hook second. The wrapper fails if either hook fails.
- `--remove` restores the original user hook and deletes the manager's copies. A framework-only hook is deleted.
- A symlinked hook is skipped with a warning rather than followed or replaced, both during install and during removal. If a previously chained hook was replaced by a symlink, removal leaves the symlink and its copies intact with a warning instead of redirecting execution.
- A partial hook-chaining failure cleans up its user copy, framework copy, and temporary wrapper before rollback runs.
- The copied `scripts/install-hooks.sh` follows the same marker, user-copy, framework-copy, and symlink rules. Its hook bodies are embedded, so it works in every profile without a separate hooks directory.
- Non-Git targets install successfully with zero hooks.

## Environment and portability

- The CLI is Bash-first. It was developed and verified on Linux x86_64 with GNU Bash 5.3.9, GNU coreutils, and POSIX `sed`/`awk`. No Node.js or Python runtime is required; the optional JSON check is skipped with a warning when `python3` is absent.
- A SHA-256 tool is required for manifest hashes: `sha256sum` is preferred, with `shasum -a 256` as a fallback. Git is optional and only used for hook installation and hook-state detection.
- The full suite passes with an empty environment, `PATH=/usr/bin:/bin`, `LC_ALL=C`, and `LANG=C`, with `TMPDIR` defaulting to `/tmp`; target paths with spaces, dash-prefixed targets after `--`, symlinked target directories, Git targets, and non-Git targets are exercised.
- On a non-Git target, install succeeds with zero hooks and a warning for each skipped hook. On a Git work tree, existing hooks are chained and restored on removal; symlinked hooks are skipped and never followed.
- macOS, WSL, Windows, and non-GNU userlands have **not** been executed in this repository. Portable conventions are used where a fallback exists, but no coverage is claimed for those platforms. Record actual results before asserting support.

## External integrations (declaration only)

`--with` records an explicit opt-in in the manifest and writes `.agentic/INTEGRATIONS.md`. That advisory file contains the upstream manual command and safety notes. `agentic-init` never downloads, installs, executes, or wires these tools; it does not touch hooks, `AGENTS.md`, `docs/TASKS.md`, or quality gates on their behalf. Canonical project rules always take precedence. Full vendoring/wiring is deferred until after stack detection and profile work.

## Safety contract

- Read-only commands never create or modify files.
- Preflight runs before mutating actions, so an invalid path yields `4` before any plan or write.
- No existing user file is silently overwritten: hash comparison, explicit conflict reporting, backup, and `--force` consent are mandatory.
- Backup primitives refuse absolute or `..` paths, symlinked path components, backup directories outside the target's `.agentic/` state root, and pre-existing symlinks at a backup destination.
- Missing facts stay `TBD`; the installer does not invent a stack, product requirement, or external tool.
