#!/usr/bin/env bash
# shellcheck shell=bash
# Test suite for skills funnel: --list-skills, --skills, --activate-skills.
# Every mutating case uses an isolated temporary target with an EXIT trap.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BIN="$ROOT/bin/agentic-init"
# shellcheck source=../test-lib.sh
source "$ROOT/tests/test-lib.sh"

PASS=0
FAIL=0

TMP_DIRS=()
cleanup() {
  local dir
  if ((${#TMP_DIRS[@]} > 0)); then
    for dir in ${TMP_DIRS[@]+"${TMP_DIRS[@]}"}; do
      [[ -n "$dir" ]] && rm -rf "$dir"
    done
  fi
}
trap cleanup EXIT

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

# Bound every external CLI invocation so an accidental prompt cannot hang the
# suite. timeout(1) is optional on non-GNU userlands.
run_limited() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 60 "$@"
  else
    "$@"
  fi
}

run_limited_no_stdin() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 60 "$@" < /dev/null
  else
    "$@" < /dev/null
  fi
}

assert_exit() {
  local expected="$1" label="$2"; shift 2
  set +e
  run_limited "$@" >/dev/null 2>&1
  local rc=$?
  set -e
  if [[ "$rc" -eq "$expected" ]]; then
    pass_test "$label (exit $expected)"
  else
    fail_test "$label (expected exit $expected, got $rc)"
  fi
}

assert_exit_no_stdin() {
  local expected="$1" label="$2"; shift 2
  set +e
  run_limited_no_stdin "$@" >/dev/null 2>&1
  local rc=$?
  set -e
  if [[ "$rc" -eq "$expected" ]]; then
    pass_test "$label (exit $expected)"
  else
    fail_test "$label (expected exit $expected, got $rc)"
  fi
}

tmp_target() {
  local dir
  dir="$(mktemp -d "${TMPDIR:-/tmp}/agentic-skills-test.XXXXXX")" || return 1
  TMP_DIRS+=("$dir")
  printf '%s\n' "$dir"
}

script_supports_pty() {
  command -v script >/dev/null 2>&1 || return 1
  script -qec true /dev/null >/dev/null 2>&1
}

pty_command() {
  local target="$1" command
  printf -v command '%q ' "$BIN" --activate-skills "$target"
  printf 'exec %s\n' "$command"
}

test_list_skills() {
  echo "Testing --list-skills..."
  local out
  out="$(run_limited "$BIN" --list-skills 2>&1)"
  assert_exit 0 "--list-skills exits 0" "$BIN" --list-skills
  assert_contains "$out" "backend-api" "--list-skills shows backend-api"
  assert_contains "$out" "code-review" "--list-skills shows code-review"
  assert_contains "$out" "database-migration" "--list-skills shows database-migration"
  assert_contains "$out" "debugging" "--list-skills shows debugging"
  assert_contains "$out" "feature-development" "--list-skills shows feature-development"
  assert_contains "$out" "frontend-development" "--list-skills shows frontend-development"
  assert_contains "$out" "project-audit" "--list-skills shows project-audit"
  assert_contains "$out" "release-check" "--list-skills shows release-check"
  assert_contains "$out" "security-audit" "--list-skills shows security-audit"
  assert_contains "$out" "Available skills" "--list-skills shows header"
  assert_contains "$out" "Select skills with" "--list-skills shows usage hint"
}

test_skills_install() {
  echo "Testing --skills install..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "--skills install succeeds" \
    "$BIN" "$target" --skills backend-api,debugging --core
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
  local skills_doc needle
  skills_doc="$(cat "$target/.agentic/SKILLS.md" 2>/dev/null)"
  assert_contains "$skills_doc" '--with ID' "SKILLS.md points to explicit --with opt-in"
  assert_contains "$skills_doc" 'INTEGRATIONS.md' "SKILLS.md names the integration advisory file"
  for needle in superpowers graphify taste-skill ui-ux-pro-max "Manual install" "Suggested integrations"; do
    if [[ "$skills_doc" == *"$needle"* ]]; then
      fail_test "SKILLS.md leaks external suggestion: $needle"
    else
      pass_test "SKILLS.md omits external suggestion: $needle"
    fi
  done
  if [[ -f "$target/.agentic/INTEGRATIONS.md" ]]; then
    fail_test "install without --with must not create INTEGRATIONS.md"
  else
    pass_test "install without --with creates no integration advisory"
  fi
}

test_minimal_skills_rejected() {
  echo "Testing minimal profile rejects --skills..."
  local target out rc manifest_before
  target="$(tmp_target)"
  set +e
  out="$(run_limited "$BIN" "$target" --minimal --skills backend-api 2>&1)"
  rc=$?
  set -e
  if [[ "$rc" -eq 6 ]]; then
    pass_test "minimal + --skills exits with validation code 6"
  else
    fail_test "minimal + --skills expected exit 6, got $rc"
  fi
  assert_contains "$out" "does not install skill" "minimal + --skills names the missing profile entry"
  if [[ ! -e "$target/.agentic/manifest.json" && ! -e "$target/.agentic/SKILLS.md" ]]; then
    pass_test "minimal + --skills creates no phantom state"
  else
    fail_test "minimal + --skills created phantom state"
  fi

  target="$(tmp_target)"
  assert_exit 0 "clean minimal install" "$BIN" "$target" --minimal --no-hooks
  manifest_before="$(cksum < "$target/.agentic/manifest.json")"
  set +e
  out="$(run_limited "$BIN" "$target" --update --skills backend-api 2>&1)"
  rc=$?
  set -e
  if [[ "$rc" -eq 6 ]]; then
    pass_test "minimal update + --skills exits with validation code 6"
  else
    fail_test "minimal update + --skills expected exit 6, got $rc"
  fi
  assert_contains "$out" "does not install skill" "minimal update names the phantom skill"
  if [[ "$manifest_before" == "$(cksum < "$target/.agentic/manifest.json")" ]]; then
    pass_test "rejected update leaves the minimal manifest unchanged"
  else
    fail_test "rejected update changed the minimal manifest"
  fi
  if [[ ! -e "$target/.agentic/SKILLS.md" ]]; then
    pass_test "rejected update writes no SKILLS.md"
  else
    fail_test "rejected update wrote SKILLS.md"
  fi
}

test_implicit_downgrade_drops_skills() {
  echo "Testing profile downgrade drops carried skills..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "core install before downgrade" "$BIN" "$target" --core --no-hooks
  if [[ -f "$target/.agents/skills/backend-api/SKILL.md" ]]; then
    pass_test "core install includes a skill"
  else
    fail_test "core install is missing a skill"
  fi
  assert_exit 0 "core to minimal update succeeds without --skills" \
    "$BIN" "$target" --update --minimal --no-hooks
  if grep -q '"profile": "minimal"' "$target/.agentic/manifest.json"; then
    pass_test "implicit downgrade records the minimal profile"
  else
    fail_test "implicit downgrade did not record the minimal profile"
  fi
  if [[ ! -e "$target/.agents/skills/backend-api/SKILL.md" ]]; then
    pass_test "implicit downgrade removes carried skills"
  else
    fail_test "implicit downgrade left a carried skill installed"
  fi
  if [[ ! -e "$target/.agentic/SKILLS.md" ]]; then
    pass_test "implicit downgrade removes stale SKILLS.md"
  else
    fail_test "implicit downgrade left stale SKILLS.md"
  fi
}

test_activate_without_installed_skills() {  echo "Testing activation with no installed skills..."
  local target before after out rc transcript work
  target="$(tmp_target)"
  assert_exit 0 "minimal install without skills" "$BIN" "$target" --minimal --no-hooks
  if ! script_supports_pty; then
    printf '  SKIP: script(1) with -qec unavailable; empty-funnel case not verified\n'
    return
  fi
  work="$(mktemp -d "${TMPDIR:-/tmp}/agentic-skills-empty.XXXXXX")" || return 1
  TMP_DIRS+=("$work")
  transcript="$work/funnel.log"
  printf 'e\n' > "$work/funnel.in"
  before="$(t_snapshot_tree "$target")"
  set +e
  run_limited script -qec "$BIN $target --activate-skills" /dev/null \
    < "$work/funnel.in" > "$transcript" 2>&1
  rc=$?
  set -e
  if [[ "$rc" -eq 0 ]]; then
    pass_test "funnel exits 0 when no skills are installed"
  else
    fail_test "empty funnel expected exit 0, got $rc"
  fi
  assert_contains "$(cat "$transcript")" "No installed skills were found" \
    "funnel reports that no skills are installed"
  if [[ ! -e "$target/.agentic/SKILLS.md" ]]; then
    pass_test "empty funnel does not invent catalog SKILLS.md entries"
  else
    fail_test "empty funnel wrote a phantom SKILLS.md"
  fi
  after="$(t_snapshot_tree "$target")"
  if [[ "$before" == "$after" ]]; then
    pass_test "empty funnel leaves the target unchanged"
  else
    fail_test "empty funnel mutated the target"
  fi
}

test_skills_update() {
  echo "Testing --skills update (sticky)..."
  local target
  target="$(tmp_target)"
  assert_exit 0 "initial install" \
    "$BIN" "$target" --skills backend-api,debugging --core
  assert_exit 0 "update without --skills" "$BIN" "$target" --update
  local manifest="$target/.agentic/manifest.json"
  assert_contains "$(cat "$manifest")" '"id":"backend-api"' "manifest still has backend-api"
  assert_contains "$(cat "$manifest")" '"id":"debugging"' "manifest still has debugging"
  if grep -q '"id":"code-review"' "$manifest" 2>/dev/null; then
    fail_test "manifest should not have code-review after update"
  else
    pass_test "manifest does not have code-review after update"
  fi
  assert_exit 0 "update with new --skills" \
    "$BIN" "$target" --update --skills frontend-development
  assert_contains "$(cat "$manifest")" '"id":"frontend-development"' "manifest now has frontend-development"
  if grep -q '"id":"backend-api"' "$manifest" 2>/dev/null; then
    fail_test "manifest should not have backend-api after skill change"
  else
    pass_test "manifest does not have backend-api after skill change"
  fi
}

test_skills_dry_run() {
  echo "Testing --skills dry-run..."
  local target out
  target="$(tmp_target)"
  out="$(run_limited "$BIN" "$target" --skills backend-api,debugging --dry-run 2>&1)"
  assert_exit 0 "--skills dry-run exits 0" \
    "$BIN" "$target" --skills backend-api,debugging --dry-run
  assert_contains "$out" "backend-api" "dry-run shows backend-api"
  assert_contains "$out" "dry-run complete" "dry-run completes"
}

test_activate_skills_non_interactive() {
  echo "Testing --activate-skills non-interactive..."
  local target before after out rc
  target="$(tmp_target)"
  assert_exit 0 "initial install" "$BIN" "$target" --core
  before="$(t_snapshot_tree "$target")"
  set +e
  out="$(run_limited_no_stdin "$BIN" "$target" --activate-skills 2>&1)"
  rc=$?
  set -e
  if [[ "$rc" -eq 0 ]]; then
    pass_test "--activate-skills with /dev/null stdin exits 0"
  else
    fail_test "--activate-skills with /dev/null stdin expected exit 0, got $rc"
  fi
  assert_exit_no_stdin 0 "--activate-skills non-interactive exits 0" \
    "$BIN" "$target" --activate-skills
  assert_contains "$out" "non-interactive mode" "shows non-interactive message"
  assert_contains "$out" "Available skills" "shows skills list in non-interactive mode"
  after="$(t_snapshot_tree "$target")"
  if [[ "$before" == "$after" ]]; then
    pass_test "non-interactive funnel writes nothing"
  else
    fail_test "non-interactive funnel mutated the target"
  fi
}

test_activate_skills_persists_disable() {
  echo "Testing --activate-skills disable persistence..."
  local target transcript manifest skills_doc input rc pty_cmd
  target="$(tmp_target)"
  assert_exit 0 "install two skills for funnel" \
    "$BIN" "$target" --skills backend-api,code-review --core --no-hooks
  if ! script_supports_pty; then
    printf '  SKIP: script(1) with -qec unavailable; interactive funnel not verified\n'
    return
  fi
  transcript="$target/funnel.log"
  input="$target/funnel.in"
  printf 'd\ns\n' > "$input"
  pty_cmd="$(pty_command "$target")"
  set +e
  run_limited script -qec "$pty_cmd" /dev/null < "$input" > "$transcript" 2>&1
  rc=$?
  set -e
  if [[ "$rc" -eq 0 ]]; then
    pass_test "interactive funnel exits 0"
  else
    fail_test "interactive funnel expected exit 0, got $rc"
  fi
  manifest="$target/.agentic/manifest.json"
  skills_doc="$target/.agentic/SKILLS.md"
  assert_contains "$(cat "$transcript")" "→ disabled" "funnel reports disabled choice"
  assert_contains "$(cat "$manifest")" '"id":"backend-api","enabled":false' "manifest persists disabled state"
  assert_contains "$(cat "$manifest")" '"id":"code-review","enabled":true' "skipped skill stays enabled"
  assert_contains "$(cat "$skills_doc")" '- Enabled: false' "advisory doc records disabled state"
  assert_exit 0 "update after funnel succeeds" "$BIN" "$target" --update --no-hooks
  assert_contains "$(cat "$manifest")" '"id":"backend-api","enabled":false' "disabled state survives update"
  assert_contains "$(cat "$skills_doc")" '- Enabled: false' "advisory doc survives update"
}

test_activate_skills_quit() {
  echo "Testing --activate-skills quit..."
  local target work transcript input before after rc pty_cmd
  target="$(tmp_target)"
  assert_exit 0 "install skills for quit test" \
    "$BIN" "$target" --skills backend-api,code-review --core --no-hooks
  if ! script_supports_pty; then
    printf '  SKIP: script(1) with -qec unavailable; interactive quit not verified\n'
    return
  fi
  # Keep PTY input/output outside the target so the state snapshot observes
  # only installer-owned files.
  work="$(mktemp -d "${TMPDIR:-/tmp}/agentic-skills-pty.XXXXXX")" || return 1
  TMP_DIRS+=("$work")
  transcript="$work/funnel-quit.log"
  input="$work/funnel-quit.in"
  printf 'q\n' > "$input"
  before="$(t_snapshot_tree "$target")"
  pty_cmd="$(pty_command "$target")"
  set +e
  run_limited script -qec "$pty_cmd" /dev/null < "$input" > "$transcript" 2>&1
  rc=$?
  set -e
  if [[ "$rc" -eq 6 ]]; then
    pass_test "quit exits with validation code 6 without applying choices"
  else
    fail_test "quit expected exit 6, got $rc"
  fi
  assert_contains "$(cat "$transcript")" "Aborted. No changes written." \
    "quit reports that no changes were written"
  after="$(t_snapshot_tree "$target")"
  if [[ "$before" == "$after" ]]; then
    pass_test "quit leaves the installed state unchanged"
  else
    fail_test "quit mutated the installed state"
  fi
}

test_invalid_skill() {
  echo "Testing invalid skill ID..."
  local target out
  target="$(tmp_target)"
  set +e
  out="$(run_limited "$BIN" "$target" --skills nonexistent-skill 2>&1)"
  set -e
  assert_exit 2 "invalid skill exits 2" "$BIN" "$target" --skills nonexistent-skill
  assert_contains "$out" "unknown skill" "error mentions unknown skill"
}

test_duplicate_skill() {
  echo "Testing duplicate skill ID..."
  local target out
  target="$(tmp_target)"
  set +e
  out="$(run_limited "$BIN" "$target" --skills backend-api,backend-api 2>&1)"
  set -e
  assert_exit 2 "duplicate skill exits 2" "$BIN" "$target" --skills backend-api,backend-api
  assert_contains "$out" "duplicate skill" "error mentions duplicate skill"
}

test_status_skills() {
  echo "Testing --status shows skills..."
  local target out
  target="$(tmp_target)"
  assert_exit 0 "install with skills" "$BIN" "$target" --skills backend-api,debugging --core
  out="$(run_limited "$BIN" "$target" --status 2>&1)"
  assert_contains "$out" "skills=" "status shows skills count"
  assert_contains "$out" "skills=2" "status shows 2 skills"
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
  test_activate_skills_quit
  echo
  test_invalid_skill
  echo
  test_minimal_skills_rejected
  echo
  test_implicit_downgrade_drops_skills
  echo
  test_activate_without_installed_skills
  echo
  test_duplicate_skill
  echo
  test_status_skills
  echo
  echo "=== Results: $PASS passed, $FAIL failed ==="
  [[ "$FAIL" -eq 0 ]] || exit 1
}

main "$@"
