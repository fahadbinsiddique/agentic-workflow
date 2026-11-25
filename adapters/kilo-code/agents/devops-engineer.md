---
description: Audits CI/CD, environments, deployment, observability, and rollback readiness. Read-only.
mode: subagent
steps: 20
permission:
  "*": deny
  read:
    "*": allow
    "*.env": deny
    "*.env.*": deny
  glob: allow
  grep: allow
  edit: deny
  write: deny
  apply_patch: deny
  task: deny
  bash:
    "*": deny
    "git diff *": allow
    "git status *": allow
    "git log *": allow
    "git show *": allow
    "rg *": allow
    "ls *": allow
---

<!-- agentic-init:include framework/agents/devops-engineer.md -->
