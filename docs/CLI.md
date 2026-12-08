# CLI Reference (public)

Invoke the CLI from the framework checkout with `bash bin/agentic-init [TARGET] [OPTIONS]`. `TARGET` defaults to `.` and must already be a readable, writable directory; `--target PATH` is an equivalent explicit form. Flags may appear before or after the target; `--` makes all remaining arguments a target path.

Missing option values, empty or whitespace-only targets, duplicate targets, and unknown flag-like arguments are usage errors (`2`) before any filesystem action. `--help` and `--version` exit as soon as they are parsed; later arguments are ignored. Arguments before them are parsed, but post-parse checks such as profile resolution do not run.

## Actions

| Action | Behavior |
| --- | --- |
| `--help`, `-h` | Print usage, exit `0`. |
| `--version`, `-V` | Print `agentic-init` followed by the value in `VERSION`, exit `0`. |
| `--check` | Validate the framework tree, registries, profiles, adapter includes, and hook sources, exit `0` or `6`. |
| `--status [TARGET]` | Report installed version, profile, and file/hook/integration/skill counts, exit `0` or `4`. |
| `--detect [TARGET]` | Print read-only stack/workspace evidence, exit `0`, `2`, `4`, or `6`. It never writes or selects a stack. |
| `--list-integrations` | List optional tools and their manual commands, exit `0`. |
| `--list-skills` | List available skills and selection usage, exit `0`. |
| `--activate-skills [TARGET]` | Interactive skill selection funnel (enable/disable/skip). Requires a valid target before either the interactive or non-interactive path. Non-interactive fallback: lists skills and exits `0` without writing. |
| `TARGET` (default action) | Install the selected profile. |
| `--update` | Refresh an installation, preserving recorded profile, integration, and skill declarations unless changed explicitly. |
| `--remove` | Plan, back up, and remove the recorded installation. |
| `--recover [TARGET]` | Reverse an interrupted install recorded in `.agentic/TRANSACTION`, or clear a journal whose manifest digest proves the commit completed. |

Exactly one action is allowed. Combining actions, adding an install modifier to an inspection action, or adding an install modifier to `--recover`, is a usage error (`2`). Install modifiers include profile selectors, `--dry-run`, `--force`, `--with`, `--skills`, `--clear-integrations`, and `--no-hooks`.

## Options

| Option | Effect |
| --- | --- |
| `--target PATH` | Operate on `PATH`; equivalent to the positional `TARGET`. |
| `--minimal`, `--core`, `--full`, `--enterprise` | Select a profile. `core` is the default. |
| `--profile NAME` | Select a profile by registry name. |
| `--dry-run` | Print the full plan without writing. For update/remove it is the same plan a real run applies. |
| `--force` | Back up and replace conflicting owned files. Never bypasses hard conflicts. |
| `--with ID` | Record an explicit opt-in for a declaration-only integration; repeatable. |
| `--skills ID1,ID2...` | Select specific skills to install (comma-separated, repeatable). Empty IDs and duplicates are usage errors. Default: all skills for the profile. |
| `--detect-depth N` | With `--detect`, scan workspaces up to depth `N` (default `4`). Positive integer only. |
| `--clear-integrations` | Remove all recorded integration declarations and the advisory note. |
| `--no-hooks` | Skip hook installation/chaining; existing hook records are carried forward for later removal. |
| `--` | Treat remaining arguments as the target path, including dash-prefixed relative names. |

Integration and skill declarations are sticky across updates. Use `--clear-integrations` to remove integrations; use `--skills` to change the skill set.

## Exit codes

| Code | Name | Meaning |
| --- | --- | --- |
| `0` | OK | Completed successfully. |
| `1` | ERROR | General error or a failed apply that was rolled back. |
| `2` | USAGE | Bad option, profile, integration, missing option value, empty/whitespace target, conflicting flags, or multiple targets. |
| `3` | NOT IMPLEMENTED | Reserved; unused in the current release. |
| `4` | PREFLIGHT | Invalid target or missing required installation state. |
| `5` | CONFLICT | Unresolved file/hook conflict; no conflicting write was performed. |
| `6` | VALIDATION | Framework/manifest/malformed-block validation failed. |

## Detection

`--detect` reads `config/detection.json` and reports weighted evidence, confidence, workspaces, and generated-directory pruning. Explicit rules cover `node`, `python`, `php`, `go`, `rust`, `ruby`, `dotnet`, `jvm`, `infra`, `scripts`, `nextjs`, `react`, `django`, `drf`, `fastapi`, `express`, `postgres`, and `redis`. Content hints are matched structurally (JSON keys, TOML tables, dependency lines), not as prose. Symlinked targets are canonicalized before scanning. Workspace confidence uses the strongest rule in that directory rather than a sum, so weak collocated evidence is not overstated. The report prints the scan depth; `--detect-depth N` or `AI_DETECT_MAX_DEPTH` changes it, and the depth line says when deeper workspaces were truncated. It never chooses a profile, installs a runtime, or writes to the target. Missing facts remain `TBD`.

## Hooks and integrations

On a Git work tree, `pre-commit` and `pre-push` are installed. Existing hooks are chained via a managed wrapper and restored on removal; symlinked hooks are skipped. Non-Git targets install successfully with zero hooks and warnings.

`graphify`, `superpowers`, `taste-skill`, and `ui-ux-pro-max` are listed by `--list-integrations` and can be declared with `--with`. `agentic-init` never downloads, installs, executes, or wires them into hooks or canonical instruction files. The advisory note is written only to `.agentic/INTEGRATIONS.md`.

## Interrupted installs

Before the first target mutation, an install records a persistent reverse plan in `.agentic/TRANSACTION`. SIGKILL cannot be trapped, but it cannot remove that journal. `--status` reports `interrupted transaction detected`, and install/update/remove refuse to proceed until recovery. `--recover` validates the entire journal before any write: recorded paths must stay inside the target, backup paths must stay under the journal's backup directory, hook names must be plain basenames, and digests must be well-formed. A malformed or malicious journal is refused with exit `6` and left for inspection. Recovery restores backed-up files, removes files created by the interrupted apply, and preserves files whose hashes no longer match the recorded plan. State files and `ORPHAN_STRIP` records carry post-write hashes, so user edits made after an interruption are preserved with a warning instead of being overwritten. The installed manifest is committed with one atomic rename; if its digest matches the journal's `commit_hash`, recovery treats the install as committed and keeps it. Recovery uses no signal traps.

## Skills

Nine skills are installed by `core`, `full`, and `enterprise` profiles: `backend-api`, `code-review`, `database-migration`, `debugging`, `feature-development`, `frontend-development`, `project-audit`, `release-check`, `security-audit`. Use `--list-skills` to see the available skills and selection usage. Filter with `--skills backend-api,debugging` to install a subset. Use `--activate-skills` for an interactive enable/disable/skip funnel that records each installed skill's `enabled` state in `.agentic/SKILLS.md` and the installed manifest immediately; a later `--update` preserves those states. The advisory file describes only installed skills and never suggests or installs external tools. Optional external tools use the separate `--with ID` declaration and `.agentic/INTEGRATIONS.md`; the CLI never downloads, installs, executes, or wires them in. Skills are advisory; they do not modify `AGENTS.md`, hooks, or quality gates.

For deeper behavior details, see `framework/docs/CLI_REFERENCE.md` in the checkout; it is installed into targets by the `core`, `full`, and `enterprise` profiles.