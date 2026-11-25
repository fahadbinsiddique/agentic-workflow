#!/usr/bin/env bash
# Report detected stack evidence without choosing or installing anything.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

found=0
report() {
  printf '  found: %s\n' "$1"
  found=$((found + 1))
}

printf 'Stack evidence in %s\n' "$ROOT"
printf 'This script is read-only. It does not select a stack or install dependencies.\n\n'

printf 'Node / JavaScript:\n'
for file in package.json package-lock.json pnpm-lock.yaml yarn.lock bun.lockb; do
  [[ -f "$file" ]] && report "$file"
done

printf '\nPython:\n'
for file in manage.py pyproject.toml requirements.txt Pipfile poetry.lock; do
  [[ -f "$file" ]] && report "$file"
done

printf '\nOther language ecosystems:\n'
for file in composer.json go.mod Cargo.toml Gemfile; do
  [[ -f "$file" ]] && report "$file"
done
shopt -s nullglob
for file in *.csproj *.sln; do
  [[ -f "$file" ]] && report "$file"
done

printf '\nInfrastructure and CI:\n'
for file in Dockerfile docker-compose.yml compose.yml; do
  [[ -f "$file" ]] && report "$file"
done
[[ -d .github/workflows ]] && report ".github/workflows/"
[[ -d .devcontainer ]] && report ".devcontainer/"

printf '\nConfiguration state:\n'
if grep -Eq '^(SETUP|FORMAT_CHECK|LINT|TYPECHECK|TEST|E2E_TEST|BUILD|MIGRATION_CHECK|SECURITY_SCAN)_CMD="[^"]+' .agent/quality.conf 2>/dev/null; then
  printf '  quality checks: configured\n'
else
  printf '  quality checks: not configured (bootstrap mode)\n'
fi

printf '\n'
if ((found == 0)); then
  printf 'No application stack detected. The repository is still a framework scaffold.\n'
else
  printf 'Review the evidence above. Record the stack decision in docs/ADR.md,\n'
  printf 'update docs/PROJECT_PROFILE.md, and configure .agent/quality.conf.\n'
fi
