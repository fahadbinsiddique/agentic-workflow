#!/usr/bin/env bash
# agentic-init zero-dependency test aggregator.
# Runs every structural and behavioral suite; fails if any suite fails.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

suites=(
  tests/structure/p1-structure.sh
  tests/installer/p2-structure.sh
  tests/installer/p2-libraries.sh
  tests/installer/p2-cli.sh
  tests/installer/p3-structure.sh
  tests/merger/p3-merge.sh
  tests/installer/p3-install.sh
  tests/installer/p3-hooks.sh
  tests/installer/p3-rollback.sh
  tests/installer/p3-interrupted-install.sh
  tests/installer/p3-journal-failclosed.sh
  tests/detector/p4-structure.sh
  tests/detector/p4-detect.sh
  tests/profiles/p5-structure.sh
  tests/profiles/p5-profiles.sh
  tests/adapters/p6-adapters.sh
  tests/updater/p7-update.sh
  tests/updater/p7-remove.sh
  tests/detector/p8-edge.sh
  tests/installer/p8-existing-files.sh
  tests/installer/p8-targets.sh
  tests/profiles/p8-switches.sh
  tests/updater/p8-lifecycle.sh
  tests/integrations/p8-optional-tools.sh
  tests/skills/skills-funnel.sh
)

suite_fail=0
for suite in "${suites[@]}"; do
  printf '\n===== %s =====\n' "$suite"
  if bash "$suite"; then
    printf -- '===== %s: PASS =====\n' "$suite"
  else
    printf -- '===== %s: FAIL =====\n' "$suite" >&2
    suite_fail=$((suite_fail + 1))
  fi
done

printf '\n===== Summary =====\n'
printf 'Suites run: %d\nSuites failed: %d\n' "${#suites[@]}" "$suite_fail"
((suite_fail == 0)) || exit 1
exit 0
