---
description: Audits authentication, authorization, input handling, secrets, dependencies, and deployment security. Read-only.
mode: subagent
steps: 24
permissions:
  - action: edit
    resource: "*"
    effect: deny
  - action: subagent
    resource: "*"
    effect: deny
  - action: external_directory
    resource: "*"
    effect: deny
  - action: shell
    resource: "*"
    effect: deny
  - action: shell
    resource: "bash scripts/quality-gate.sh*"
    effect: allow
  - action: shell
    resource: "bash scripts/validate-docs.sh*"
    effect: allow
  - action: shell
    resource: "git status*"
    effect: allow
  - action: shell
    resource: "git diff*"
    effect: allow
  - action: shell
    resource: "git log*"
    effect: allow
  - action: shell
    resource: "git show*"
    effect: allow
  - action: shell
    resource: "rg *"
    effect: allow
  - action: shell
    resource: "ls *"
    effect: allow
---

<!-- agentic-init:include framework/agents/security-auditor.md -->
