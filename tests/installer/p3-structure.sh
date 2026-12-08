#!/usr/bin/env bash
# P3 structural gate: manifest-driven installer modules, registries, and tests.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

required=(
  config/manifest.json config/integrations.json
  lib/manifest.sh lib/render.sh lib/merge.sh lib/hooks.sh lib/integrations.sh lib/journal.sh
  tests/merger/p3-merge.sh
  tests/installer/p3-structure.sh
  tests/installer/p3-install.sh
  tests/installer/p3-hooks.sh
  tests/installer/p3-rollback.sh
  tests/installer/p3-interrupted-install.sh
  framework/docs/CLI_REFERENCE.md
)
missing=0
for file in ${required[@]+"${required[@]}"}; do
  if [[ ! -s "$file" ]]; then
    t_fail "missing or empty: $file"
    missing=$((missing + 1))
  fi
done
((missing == 0)) && t_pass "P3 files present (${#required[@]})"

if grep -q '"schema": "1"' config/manifest.json && \
   grep -q '"schema": "1"' config/integrations.json; then
  t_pass "both registries declare schema 1"
else
  t_fail "both registries declare schema 1"
fi

entry_count="$(grep -c '{"entry":"' config/manifest.json)"
if (( entry_count > 0 )); then
  t_pass "source manifest has $entry_count entries"
else
  t_fail "source manifest has no entries"
fi

integration_count="$(grep -c '{"integration":"' config/integrations.json)"
if (( integration_count > 0 )); then
  t_pass "integration registry has $integration_count entries"
else
  t_fail "integration registry has no entries"
fi

t_status 0 "CLI integrity check passes with manifests" bin/agentic-init --check

t_summary
