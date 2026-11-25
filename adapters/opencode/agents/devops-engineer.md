---
description: Audits CI/CD, environments, deployment, observability, and rollback readiness. Read-only.
mode: subagent
steps: 20
permissions:
  - action: edit
    resource: "*"
    effect: deny
  - action: shell
    resource: "*"
    effect: deny
  - action: subagent
    resource: "*"
    effect: deny
  - action: external_directory
    resource: "*"
    effect: deny
  - action: shell
    resource: "git status*"
    effect: allow
  - action: shell
    resource: "git log*"
    effect: allow
  - action: shell
    resource: "git diff*"
    effect: allow
  - action: shell
    resource: "docker ps*"
    effect: allow
  - action: shell
    resource: "docker images*"
    effect: allow
  - action: shell
    resource: "kubectl get pods*"
    effect: allow
  - action: shell
    resource: "kubectl get deployments*"
    effect: allow
  - action: shell
    resource: "kubectl get services*"
    effect: allow
  - action: shell
    resource: "kubectl get events*"
    effect: allow
  - action: shell
    resource: "kubectl get nodes*"
    effect: allow
  - action: shell
    resource: "kubectl get namespaces*"
    effect: allow
  - action: shell
    resource: "kubectl get secret*"
    effect: deny
  - action: shell
    resource: "helm list*"
    effect: allow
  - action: shell
    resource: "ls *"
    effect: allow
  - action: shell
    resource: "rg *"
    effect: allow
---

<!-- agentic-init:include framework/agents/devops-engineer.md -->
