# Scripts

Deterministic automation shared by humans, agents, Git hooks, and CI.

| Script | Purpose |
| --- | --- |
| `validate-docs.sh` | Validate installed files, links, task schema, skills, agents, JSON/YAML, and shell syntax from `.agentic/manifest.json` |
| `quality-gate.sh` | Run documentation plus configured stack-specific checks; never reports a false pass |
| `install-hooks.sh` | Chain pre-commit and pre-push hooks without replacing user hooks; honors `core.hooksPath` |
| `new-session.sh` | Archive the current handoff and start a new session handoff |
| `detect-stack.sh` | Thin read-only wrapper for `agentic-init --detect`; no rules of its own |

## Quality Gate Results

| Result | Meaning | Exit |
| --- | --- | --- |
| `PASS` | At least one application check ran; all configured checks passed | 0 |
| `FAIL` | A configured check failed | 1 |
| `INCOMPLETE` | Documentation passed; no application check is configured | 2 |
| `PASS (documentation only)` | Explicit `--docs-only` run; not application verification | 0 |

`--fast` runs documentation, formatting, and lint. `--full`/`--ci` also run setup, typecheck, tests, e2e, build, migrations, and security. `--docs-only` is a bootstrap waiver and must be named in evidence.

## Safety

- Scripts are read-only unless their purpose is explicitly to install hooks or create a handoff.
- `quality-gate.sh` executes commands from `.agent/quality.conf`. Treat that file as trusted project configuration.
- Hooks can be bypassed with `git commit --no-verify` or `git push --no-verify`. Any bypass must be reported in the task and handoff.
- Hooks are copied, not symlinked. Re-run `install-hooks.sh` after upgrading the framework.
- An existing different hook is preserved as `<hook>.agentic-init-user`; a managed wrapper runs it before the framework hook.
- During bootstrap, the hooks run `--docs-only`; the project owner switches them to `--fast`/`--full`.
- Scripts must not print secrets or personal data.

## Adding a Script

1. Use `#!/usr/bin/env bash` and `set -uo pipefail`. Add `-e` unless the script must accumulate failures; document the choice.
2. Resolve the repository root relative to the script, not the caller's working directory.
3. Print clear pass/fail/skip/incomplete output.
4. Avoid destructive operations; if unavoidable, require explicit confirmation.
5. Run `bash -n` and `bash scripts/validate-docs.sh`.
6. Document the script in this file and in the relevant workflow doc.
