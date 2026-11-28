#!/usr/bin/env bash
# shellcheck shell=bash
# Test suite for skills funnel: --list-skills, --skills, --activate-skills

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BIN="$ROOT/bin/agentic-init"

PASS=0
FAIL=0

pass_test() {
  local msg="$1"
  PASS=$((PASS + 1))
  printf '  PASS: %s\n' "$msg"
}

fail_test() {
  local msg="$1"
  FAIL=$((FAIL + 1))
  printf '  FAIL: %s\n' "$msg"
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    fail_test "$msg (missing: $needle)"
  else
    pass_test "$msg"
  fi
}

assert_exit() {
  local expected="$1" cmd="$2" msg="$3"
  set +e
  eval "$cmd" >/dev/null 2>&1
  local rc=$?
  set -e
  if [[ "$rc" -eq "$expected" ]]; then
    pass_test "$msg (exit $expected)"
  else
    fail_test "$msg (expected exit $expected, got $rc)"
  fi
}

tmp_target() {
  mktemp -d "${TMPDIR:-/tmp}/agentic-skills-test.XXXXXX"
}

test_list_skills() {
  echo "Testing --list-skills..."
  local out
  out="$("$BIN" --list-skills 2>&1)"
  assert_exit 0 "$BIN --list-skills" "--list-skills exits 0"
  assert_contains "$out" "backend-api" "--list-skills shows backend-api"
  assert_contains "$out" "code-review" "--list-skills shows code-review"
  assert_contains "$out" "debugging" "--list-skills shows debugging"
  assert_contains "$out" "frontend-development" "--list-skills shows frontend-development"
  assert_contains "$out" "project-audit" "--list-skills shows project-audit"
  assert_contains "$out" "security-audit" "--list-skills shows security-audit"
  assert_contains "$out" "Available skills" "--list-skills shows header"
  assert_contains "$out" "Select skills with" "--list-skills shows usage hint"
}

test_skills_install() {
  echo "Testing --skills install..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "$BIN $target --skills backend-api,debugging --core" "--skills install succeeds"
  local manifest="$target/.agentic/manifest.json"
  assert_contains "$(cat "$manifest")" '"id":"backend-api"' "manifest records backend-api"
  assert_contains "$(cat "$manifest")" '"id":"debugging"' "manifest records debugging"
  if grep -q '"id":"code-review"' "$manifest" 2>/dev/null; then
    fail_test "manifest should not have code-review"
  else
    pass_test "manifest does not have code-review"
  fi
  [[ -f "$target/.agents/skills/backend-api/SKILL.md" ]] && pass_test "backend-api SKILL.md installed" || fail_test "backend-api SKILL.md not installed"
  [[ -f "$target/.agents/skills/debugging/SKILL.md" ]] && pass_test "debugging SKILL.md installed" || fail_test "debugging SKILL.md not installed"
  [[ ! -f "$target/.agents/skills/code-review/SKILL.md" ]] && pass_test "code-review not installed" || fail_test "code-review should not be installed"
  [[ -f "$target/.agentic/SKILLS.md" ]] && pass_test "SKILLS.md created" || fail_test "SKILLS.md not created"
  rm -rf "$target"
}

test_skills_update() {
  echo "Testing --skills update (sticky)..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "$BIN $target --skills backend-api,debugging --core" "initial install"
  assert_exit 0 "$BIN $target --update" "update without --skills"
  local manifest="$target/.agentic/manifest.json"
  assert_contains "$(cat "$manifest")" '"id":"backend-api"' "manifest still has backend-api"
  assert_contains "$(cat "$manifest")" '"id":"debugging"' "manifest still has debugging"
  if grep -q '"id":"code-review"' "$manifest" 2>/dev/null; then
    fail_test "manifest should not have code-review after update"
  else
    pass_test "manifest does not have code-review after update"
  fi
  assert_exit 0 "$BIN $target --update --skills frontend-development" "update with new --skills"
  assert_contains "$(cat "$manifest")" '"id":"frontend-development"' "manifest now has frontend-development"
  if grep -q '"id":"backend-api"' "$manifest" 2>/dev/null; then
    fail_test "manifest should not have backend-api after skill change"
  else
    pass_test "manifest does not have backend-api after skill change"
  fi
  rm -rf "$target"
}

test_skills_dry_run() {
  echo "Testing --skills dry-run..."
  local target
  target="$(tmp_target)"
  local out
  out="$("$BIN" "$target" --skills backend-api,debugging --dry-run 2>&1)"
  assert_exit 0 "$BIN \"$target\" --skills backend-api,debugging --dry-run" "--skills dry-run exits 0"
  assert_contains "$out" "backend-api" "dry-run shows backend-api"
  assert_contains "$out" "dry-run complete" "dry-run completes"
  rm -rf "$target"
}

test_activate_skills_non_interactive() {
  echo "Testing --activate-skills non-interactive..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "$BIN \"$target\" --core" "initial install"
  local out
  out="$("$BIN" "$target" --activate-skills < /dev/null 2>&1)"
  assert_exit 0 "$BIN \"$target\" --activate-skills < /dev/null" "--activate-skills non-interactive exits 0"
  assert_contains "$out" "non-interactive mode" "shows non-interactive message"
  assert_contains "$out" "Available skills" "shows skills list in non-interactive mode"
  rm -rf "$target"
}

test_activate_skills_persists_disable() {
  echo "Testing --activate-skills disable persistence..."
  local target transcript manifest skills_doc
  target="$(tmp_target)"
  assert_exit 0 "$BIN \"$target\" --skills backend-api,code-review --core --no-hooks" "install two skills for funnel"
  if ! command -v script >/dev/null 2>&1; then
    fail_test "script(1) unavailable; interactive funnel not verified"
    rm -rf "$target"
    return
  fi
  transcript="$target/funnel.log"
  printf 'd\ns\n' | script -qec "$BIN --activate-skills \"$target\"" /dev/null > "$transcript" 2>&1
  manifest="$target/.agentic/manifest.json"
  skills_doc="$target/.agentic/SKILLS.md"
  assert_contains "$(cat "$transcript")" "→ disabled" "funnel reports disabled choice"
  assert_contains "$(cat "$manifest")" '"id":"backend-api","enabled":false' "manifest persists disabled state"
  assert_contains "$(cat "$manifest")" '"id":"code-review","enabled":true' "skipped skill stays enabled"
  assert_contains "$(cat "$skills_doc")" '- Enabled: false' "advisory doc records disabled state"
  assert_exit 0 "$BIN \"$target\" --update --no-hooks" "update after funnel succeeds"
  assert_contains "$(cat "$manifest")" '"id":"backend-api","enabled":false' "disabled state survives update"
  assert_contains "$(cat "$skills_doc")" '- Enabled: false' "advisory doc survives update"
  rm -rf "$target"
}

test_invalid_skill() {
  echo "Testing invalid skill ID..."
  local target
  target="$(tmp_target)"
  local out
  set +e
  out="$("$BIN" "$target" --skills nonexistent-skill 2>&1)"
  set -e
  assert_exit 2 "$BIN \"$target\" --skills nonexistent-skill" "invalid skill exits 2"
  assert_contains "$out" "unknown skill" "error mentions unknown skill"
  rm -rf "$target"
}

test_duplicate_skill() {
  echo "Testing duplicate skill ID..."
  local target
  target="$(tmp_target)"
  local out
  set +e
  out="$("$BIN" "$target" --skills backend-api,backend-api 2>&1)"
  set -e
  assert_exit 2 "$BIN \"$target\" --skills backend-api,backend-api" "duplicate skill exits 2"
  assert_contains "$out" "duplicate skill" "error mentions duplicate skill"
  rm -rf "$target"
}

test_status_skills() {
  echo "Testing --status shows skills..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "$BIN \"$target\" --skills backend-api,debugging --core" "install with skills"
  local out
  out="$("$BIN" "$target" --status 2>&1)"
  assert_contains "$out" "skills=" "status shows skills count"
  assert_contains "$out" "skills=2" "status shows 2 skills"
  rm -rf "$target"
}

main() {
  echo "=== Skills Funnel Test Suite ==="
  echo
  test_list_skills
  echo
  test_skills_install
  echo
  test_skills_update
  echo
  test_skills_dry_run
  echo
  test_activate_skills_non_interactive
  echo
  test_activate_skills_persists_disable
  echo
  test_invalid_skill
  echo
  test_duplicate_skill
  echo
  test_status_skills
  echo
  echo "=== Results: $PASS passed, $FAIL failed ==="
  [[ "$FAIL" -eq 0 ]] || exit 1
}

main "$@"