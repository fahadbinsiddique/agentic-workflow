---
description: Designs and runs verification, analyzes failures, and reports evidence for a change. Does not edit source or production configuration.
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
    "bash scripts/quality-gate.sh *": allow
    "bash scripts/validate-docs.sh *": allow
---

<!-- agentic-init:include framework/agents/qa-engineer.md -->
