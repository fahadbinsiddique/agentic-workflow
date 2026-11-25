---
description: Audits authentication, authorization, input handling, secrets, dependencies, and deployment security. Read-only.
mode: subagent
steps: 24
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

<!-- agentic-init:include framework/agents/security-auditor.md -->
