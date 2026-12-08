# .opencode — OpenCode Wiring

This directory contains OpenCode-specific configuration. Project rules remain in `AGENTS.md`; do not duplicate them here.

## Configuration

Root `opencode.json` uses OpenCode V2 permission rules (`permissions`, `shell`, `subagent`):

- Ask before accessing directories outside the project (except `/tmp/opencode`).
- Deny edits to `.git/**`.
- Ask before editing or reading `.env*`, `*.pem`, `*.key`, and `id_rsa*` paths.
- Ask before push, history rewrite, destructive cleanup, `sudo`, `rm`, `dd`, `mkfs`, `shred`, `truncate`, `bash -c`, `sh -c`, and recursive `chmod`/`chown`.

These are guardrails, not a sandbox. OpenCode's base policy allows actions that no rule matches, and `shell` runs with the host user's filesystem, process, and network authority. The rule list covers common high-risk commands, not every dangerous command. Do not rely on it as the only control.

- `AGENTS.md` is auto-loaded by OpenCode.
- Skills are auto-discovered from `.agents/skills/`.

## Specialist Agents

| Agent | Mode | Access |
| --- | --- | --- |
| `architect` | subagent | No edits, no subagents; read-only Git, `rg`, and `ls` shell allowlist |
| `backend-engineer` | subagent | No edits; read-only Git, search, and docs-validation shell allowlist |
| `devops-engineer` | subagent | No edits; narrow read-only Git, Docker, Kubernetes, Helm allowlist |
| `frontend-engineer` | subagent | No edits; read-only Git, search, and docs-validation shell allowlist |
| `qa-engineer` | subagent | No edits; runs `quality-gate.sh` and read-only inspection |
| `researcher` | subagent | No edits, no shell; web and read tools only |
| `reviewer` | subagent | No edits; read-only Git and search shell allowlist |
| `security-auditor` | subagent | No edits; runs `quality-gate.sh` and read-only inspection |

The shell allowlists are deliberately narrow and do not include `cat`, `grep`, or `find`. Agents use the `read` and `grep` tools, which are governed by the permission rules. Shell access is not a data-loss-prevention boundary.

Use them from the main session:

```text
Use the reviewer subagent to review the current diff.
Use the security-auditor subagent to audit the authentication change.
```

## Adding an Agent

1. Add a portable read-only body in `framework/agents/<name>.md`.
2. Add thin frontmatter in `adapters/opencode/agents/<name>.md`: `description`, `mode: subagent`, `steps`, and `permissions`.
3. Reference the body with `<!-- agentic-init:include framework/agents/<name>.md -->`; the installer expands it at install time.
4. Keep it non-writing unless there is a specific, coordinated reason to allow writes.
5. Start with `shell "*"` deny and add only the commands the role needs.
6. Test with a small, bounded request, including a check that an unexpected command is denied.

Do not put a `README.md` inside `.opencode/agents/`; every Markdown file there is treated as an agent definition.

## Guardrails

Permissions reduce risk but do not replace tests, CI, containers, or human review. OpenCode's shell scanner may require whole-command approval for dynamic evaluation such as `eval` or malformed syntax. Keep specialist scopes narrow and review their reports.

## Compatibility

OpenCode merges project configuration with global configuration and agent rules are appended after global rules. Verify the effective permissions in your environment before relying on them for destructive operations. V1 uses `permission`, `bash`, and `task`; this project uses the V2 names.
