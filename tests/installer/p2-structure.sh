#!/usr/bin/env bash
# P2 structural gate: CLI foundation files must exist, be executable where
# required, and parse as valid Bash. Zero external dependencies.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

required=(
  bin/agentic-init
  lib/common.sh lib/validator.sh lib/backup.sh lib/journal.sh lib/installer.sh
  tests/test-lib.sh tests/run-tests.sh
  tests/installer/p2-structure.sh
  tests/installer/p2-cli.sh
  tests/installer/p2-libraries.sh
  framework/docs/CLI_REFERENCE.md
)
missing=0
for file in ${required[@]+"${required[@]}"}; do
  if [[ ! -s "$file" ]]; then
    t_fail "missing or empty: $file"
    missing=$((missing + 1))
  fi
done
((missing == 0)) && t_pass "P2 files present (${#required[@]})"

if [[ -x bin/agentic-init ]]; then
  t_pass "bin/agentic-init is executable"
else
  t_fail "bin/agentic-init is not executable"
fi

syntax_fail=0
while IFS= read -r -d '' file; do
  if ! bash -n "$file" 2>/dev/null; then
    t_fail "shell syntax: ${file#./}"
    syntax_fail=$((syntax_fail + 1))
  fi
done < <(find bin lib tests -type f \( -name '*.sh' -o -name 'agentic-init' \) -print0)
((syntax_fail == 0)) && t_pass "shell syntax valid (bin, lib, tests)"

if bash tests/structure/p1-structure.sh >/dev/null 2>&1; then
  t_pass "P1 structural gate still passes"
else
  t_fail "P1 structural gate regressed"
fi

t_summary
