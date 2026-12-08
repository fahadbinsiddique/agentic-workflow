#!/usr/bin/env bash
# P2 documentation-truth gate: current counts, profile descriptions, detection
# depth, hook paths, skill/advisory boundary, and architect permissions must
# match the shipped behavior. Historical release sections are not rewritten.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

pass_count=0
fail_count=0
pass() { printf '[PASS] %s\n' "$*"; pass_count=$((pass_count + 1)); }
fail() { printf '[FAIL] %s\n' "$*" >&2; fail_count=$((fail_count + 1)); }
check_has() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF -- "$needle" "$file"; then
    pass "$label"
  else
    fail "$label"
  fi
}
check_lacks() {
  local needle="$1" file="$2" label="$3"
  if [[ ! -f "$file" ]]; then
    fail "$label (missing $file)"
  elif grep -qF -- "$needle" "$file"; then
    fail "$label"
  else
    pass "$label"
  fi
}

suite_count="$(bash tests/run-tests.sh --list 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$suite_count" =~ ^[1-9][0-9]*$ ]]; then
  pass "runner reports $suite_count suites"
else
  fail "runner suite count is invalid: '$suite_count'"
  suite_count=0
fi

for file in docs/RELEASE_READINESS.md docs/ARCHITECTURE.md docs/ENVIRONMENT.md \
            framework/docs/KNOWN_ISSUES.md; do
  check_has "$suite_count suites" "$file" "$file records the current suite count"
  check_lacks "22 suites" "$file" "$file has no stale 22-suite count"
  check_lacks "719 assertions" "$file" "$file has no stale assertion count"
done

check_has "| \`minimal\` | \`--minimal\` | 5 |" docs/PROFILES.md \
  "PROFILES.md records the minimal entry count"
check_has "| \`core\` (default) | \`--core\` | 44 |" docs/PROFILES.md \
  "PROFILES.md records the core entry count"
check_has "| \`full\` | \`--full\` | 80 |" docs/PROFILES.md \
  "PROFILES.md records the full entry count"
check_has "| \`enterprise\` | \`--enterprise\` | 83 |" docs/PROFILES.md \
  "PROFILES.md records the enterprise entry count"
check_has "all eight canonical specialist bodies" docs/PROFILES.md \
  "PROFILES.md describes the core specialist bodies accurately"
check_lacks "two portable specialist bodies" docs/PROFILES.md \
  "PROFILES.md drops the stale two-body claim"
check_has 'adapters` array is metadata that `--check` validates' docs/PROFILES.md \
  "PROFILES.md documents consumed adapter metadata"

for file in framework/docs/CLI_REFERENCE.md docs/CLI.md; do
  check_has "--detect-depth" "$file" "$file documents --detect-depth"
  check_has "structural" "$file" "$file documents structural content hints"
  check_has "strongest rule" "$file" "$file documents workspace confidence"
  check_has "SKILLS.md" "$file" "$file documents the skills advisory"
done
check_lacks "contextual external integration suggestions" docs/CLI.md \
  "public CLI doc drops external skill suggestions"
check_has "never suggests or installs external tools" docs/CLI.md \
  "public CLI doc states the skill/integration boundary"

check_has "read-only Git, \`rg\`, and \`ls\` shell allowlist" \
  adapters/opencode/README.md "OpenCode README states the architect allowlist"
check_lacks "No edits, no shell; read/search tools only" adapters/opencode/README.md \
  "OpenCode README drops the understated architect claim"

hook_stale=0
for file in adapters/claude-code/CLAUDE.md framework/docs/AGENT_WORKFLOW.md \
            framework/templates/agent-runtime-README.md; do
  if [[ ! -f "$file" ]]; then
    fail "hook-path document missing: $file"
    hook_stale=$((hook_stale + 1))
  elif grep -qF '.agent/hooks' "$file"; then
    fail "stale .agent/hooks reference remains: $file"
    hook_stale=$((hook_stale + 1))
  fi
done
((hook_stale == 0)) && pass "hook-path documentation uses the Git hook directory"

printf '\nPassed: %d\nFailed: %d\n' "$pass_count" "$fail_count"
((fail_count == 0))
