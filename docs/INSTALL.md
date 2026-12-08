# Installation

`agentic-init` installs a versioned engineering framework into an existing project directory. It does not require a package manager, network access, Node.js, or Python at install time.

## Requirements

- A Bash-compatible shell. Development and verification used GNU Bash 5.3.9 on Linux.
- Core utilities: `find`, `sed`, `awk`, `sort`, `cut`, `tr`, `head`, `date`, `mktemp`.
- A SHA-256 tool: `sha256sum` or `shasum -a 256`.
- Git is optional. Without a Git work tree, hooks are skipped with a warning and every other feature works.

Platform evidence and limitations are recorded in [`ENVIRONMENT.md`](ENVIRONMENT.md).

## Install

```bash
git clone https://github.com/fahadbinsiddique/agentic-engineering-framework.git
cd agentic-engineering-framework
bash bin/agentic-init --check
bash bin/agentic-init --dry-run /path/to/existing/project
bash bin/agentic-init /path/to/existing/project
```

`TARGET` must already exist as a readable, writable directory. It defaults to `.` and can also be supplied with `--target PATH`. A target does not need to be empty: existing user content outside managed blocks is preserved, and owned files are backed up before replacement when they match the recorded hash.

The default profile is `core`. Choose another with `--minimal`, `--full`, `--enterprise`, or `--profile NAME`. See [`PROFILES.md`](PROFILES.md).

### Skill selection

Nine skills are installed by default with `core`, `full`, and `enterprise` profiles. Select a subset with `--skills`:

```bash
# Install only backend-api and debugging skills
bash bin/agentic-init /path/to/project --skills backend-api,debugging

# List available skills and selection usage
bash bin/agentic-init --list-skills

# Interactive skill activation funnel (requires TTY)
bash bin/agentic-init --activate-skills /path/to/project
```

Skill declarations are sticky across updates. An `--update` without `--skills` preserves the previously selected skills. Use `--skills` again to change the selection. The interactive funnel writes each enable/disable choice to `.agentic/SKILLS.md` and the installed manifest immediately; a later `--update` preserves those states. `.agentic/SKILLS.md` covers installed framework skills only. External tools use the separate `--with` declaration and `.agentic/INTEGRATIONS.md`; they are never installed or executed. If an update moves to a profile that installs no skills, carried skills are dropped; an explicit `--skills` request for a skill the profile does not install is a validation error.

## Inspect and change an installation

```bash
bash bin/agentic-init --status /path/to/project
bash bin/agentic-init --update --dry-run /path/to/project
bash bin/agentic-init --update /path/to/project
bash bin/agentic-init --remove --dry-run /path/to/project
bash bin/agentic-init --remove /path/to/project
bash bin/agentic-init --recover /path/to/project
```

`--update` keeps the recorded profile unless one is given explicitly. Reducing the profile reconciles files owned by the earlier, larger profile. `--remove` deletes recorded owned files, strips managed blocks, restores chained hooks, and retains backups under `.agentic/backups/`. `--recover` is only needed after an interrupted install; it uses `.agentic/TRANSACTION` and the atomic manifest digest to roll back an incomplete apply or clear a completed one. Recovery validates every journal path and digest before acting and refuses malformed journals, but an unfamiliar journal should still be inspected manually before recovery.

## Safety defaults

- Read-only commands (`--check`, `--status`, `--detect`, `--list-integrations`, `--list-skills`) never write to the target.
- `--activate-skills` validates the target before either path; its non-interactive fallback only lists skills and writes nothing.
- A dry-run prints the exact plan that a real run would apply.
- Conflicting files stop the operation with exit `5`; `--force` only converts owned-file conflicts into backed-up replacements. Unsafe paths, symlinked path components, and malformed records remain hard conflicts.
- Every replacement is backed up and hash-verified. A failed apply is rolled back. A SIGKILL during apply leaves a persistent transaction journal; `--status` reports it and `--recover` reverses it without relying on signal traps.
- Symlinked hooks are skipped, never followed or replaced.
- Optional external tools are **declaration only**. `--with ID` writes an advisory note; it never downloads, installs, or executes anything.

Full option and exit-code details are in [`CLI.md`](CLI.md).