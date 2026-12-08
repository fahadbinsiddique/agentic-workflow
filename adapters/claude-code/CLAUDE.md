# CLAUDE.md — Claude Code Adapter

@AGENTS.md

> The import above loads the canonical engineering contract into Claude Code's
> context. This file only adds Claude Code-specific wiring. It must not duplicate
> or contradict `AGENTS.md`.

## Required Reading Order

1. `AGENTS.md` — rules, approval matrix, Definition of Done.
2. `docs/PROJECT_PROFILE.md` — current stack, commands, and environments.
3. `docs/TASKS.md` — task states, schema, and current backlog.
4. `.agent/sessions/HANDOFF.md` — current session state.
5. Task-specific docs via the context router in `AGENTS.md`.
6. `docs/AGENT_WORKFLOW.md` — full operating manual when process detail is needed.

## Claude-Specific Notes

- **Plan before editing.** Use plan mode for architecture, database, security, dependency, and other high-risk work. Routine work inside an approved task may proceed.
- **Read-only specialists first.** Generated subagents live in `.claude/agents/` and cover architecture, backend/frontend review, QA analysis, security audit, research, DevOps review, and independent code review. Do not let a specialist edit production code unless the main session explicitly grants a disjoint file scope and worktree.
- **Skills are canonical at `.agents/skills/`.** Load `SKILL.md` files directly when the task matches their activation conditions. Do not copy skill content into this file.
- **OpenCode compatibility.** OpenCode reads `AGENTS.md` natively and also discovers `.agents/skills/`. Do not create a second rules file for OpenCode.
- **Hooks and scripts.** Use the shared scripts in `scripts/` and the Git hooks installed by `agentic-init` in the repository's Git hook directory (`git rev-parse --git-path hooks`, usually `.git/hooks/`). Do not create a separate Claude-only quality gate.
- **No duplicate instructions.** If Claude needs a tool-specific setting, put it in an adapter file and link to the canonical rule here.
- **Stop conditions.** Follow the approval matrix and stop conditions in `AGENTS.md`. If Claude Code lacks a configured subagent, perform the review as a read-only task rather than skipping it.

## Commands

```bash
bash scripts/validate-docs.sh
bash scripts/quality-gate.sh --fast
bash scripts/quality-gate.sh --full
bash scripts/install-hooks.sh
bash scripts/new-session.sh "TASK-ID summary"
```

## Working Agreement

- One atomic task at a time.
- Preserve uncommitted user changes.
- No stack, dependency, schema, or security-policy changes without approval.
- Never claim completion without verification evidence.
- Update the task, changelog, and handoff before finishing.
