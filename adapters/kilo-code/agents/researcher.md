---
description: Researches libraries, APIs, standards, and feasibility using documentation and web sources. Read-only.
mode: subagent
steps: 18
permission:
  "*": deny
  read:
    "*": allow
    "*.env": deny
    "*.env.*": deny
  glob: allow
  grep: allow
  webfetch: allow
  websearch: allow
  edit: deny
  write: deny
  apply_patch: deny
  task: deny
  bash: deny
---

<!-- agentic-init:include framework/agents/researcher.md -->
