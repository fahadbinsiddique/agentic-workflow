#!/usr/bin/env bash
# P8 profile gate: cumulative upgrades, downgrade reconciliation, and idempotency.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh
# shellcheck source=../../lib/manifest.sh
source lib/manifest.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-profiles.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

snapshot() {
  find "$1" -print 2>/dev/null | LC_ALL=C sort
}

output_has() {
  local needle="$1" label="$2" output="$3"
  if [[ "$output" == *"$needle"* ]]; then t_pass "$label"; else
    t_fail "$label (missing '$needle'; output: $output)"
  fi
}

file_count() {
  ai_manifest_files "$TARGET" | wc -l | tr -d ' '
}

profile_field() {
  ai_manifest_field "$TARGET" profile
}

TARGET="$TMP_BASE/profile-target"
mkdir -p "$TARGET"
printf '# Local Claude notes\n\nKeep this line.\n' > "$TARGET/CLAUDE.md"

# --- Minimal is the smallest install and owns no adapters. ---
t_status 0 "minimal install succeeds" "$CLI" "$TARGET" --minimal --no-hooks
t_eq "minimal" "$(profile_field)" "manifest records the minimal profile"
MINIMAL_COUNT="$(file_count)"
t_false "minimal has no OpenCode agents directory" \
  test -e "$TARGET/.opencode/agents"
t_false "minimal has no workflow file" \
  test -e "$TARGET/.github/workflows/quality-gates.yml"
t_true "minimal installs AGENTS.md" test -f "$TARGET/AGENTS.md"

# --- Each upgrade is cumulative. ---
t_status 0 "minimal to core succeeds" "$CLI" --update --profile core "$TARGET"
t_eq "core" "$(profile_field)" "manifest records the core profile"
CORE_COUNT="$(file_count)"
if (( CORE_COUNT > MINIMAL_COUNT )); then
  t_pass "core owns more files than minimal"
else
  t_fail "core owns more files than minimal ($CORE_COUNT vs $MINIMAL_COUNT)"
fi
t_true "core adds framework docs" test -f "$TARGET/docs/AGENT_WORKFLOW.md"
t_false "core has no adapter agents" test -e "$TARGET/.opencode/agents"

t_status 0 "core to full succeeds" "$CLI" --update --profile full "$TARGET"
t_eq "full" "$(profile_field)" "manifest records the full profile"
FULL_COUNT="$(file_count)"
if (( FULL_COUNT > CORE_COUNT )); then
  t_pass "full owns more files than core"
else
  t_fail "full owns more files than core ($FULL_COUNT vs $CORE_COUNT)"
fi
t_true "full adds OpenCode agents" test -f "$TARGET/.opencode/agents/architect.md"
t_true "full adds Claude agents" test -f "$TARGET/.claude/agents/reviewer.md"
t_true "full adds Kilo agents" test -f "$TARGET/.kilo/agents/qa-engineer.md"
t_true "full managed adapter keeps user content" \
  grep -qF "Keep this line." "$TARGET/CLAUDE.md"

t_status 0 "full to enterprise succeeds" "$CLI" --update --profile enterprise "$TARGET"
t_eq "enterprise" "$(profile_field)" "manifest records the enterprise profile"
ENTERPRISE_COUNT="$(file_count)"
if (( ENTERPRISE_COUNT > FULL_COUNT )); then
  t_pass "enterprise owns more files than full"
else
  t_fail "enterprise owns more files than full ($ENTERPRISE_COUNT vs $FULL_COUNT)"
fi
t_true "enterprise adds workflow files" \
  test -f "$TARGET/.github/workflows/quality-gates.yml"

# --- A downgrade is planned read-only before any file changes. ---
BEFORE="$(snapshot "$TARGET")"
downgrade_output="$("$CLI" --update --profile minimal --dry-run "$TARGET" 2>&1)"
t_status 0 "downgrade dry-run succeeds" \
  "$CLI" --update --profile minimal --dry-run "$TARGET"
output_has "ORPHAN_REMOVE" "downgrade dry-run lists owned orphans" "$downgrade_output"
output_has "ORPHAN_STRIP" "downgrade dry-run lists managed orphans" "$downgrade_output"
t_eq "$BEFORE" "$(snapshot "$TARGET")" "downgrade dry-run writes nothing"
t_eq "enterprise" "$(profile_field)" "downgrade dry-run preserves the manifest"

# --- The real downgrade reconciles every orphan. ---
t_status 0 "enterprise to minimal succeeds" "$CLI" --update --profile minimal "$TARGET"
t_eq "minimal" "$(profile_field)" "manifest records the downgraded profile"
t_eq "$MINIMAL_COUNT" "$(file_count)" "downgrade restores the minimal file set"
t_false "downgrade removes OpenCode agents" \
  test -e "$TARGET/.opencode/agents/architect.md"
t_false "downgrade removes Claude agents" \
  test -e "$TARGET/.claude/agents/reviewer.md"
t_false "downgrade removes Kilo agents" \
  test -e "$TARGET/.kilo/agents/qa-engineer.md"
t_false "downgrade removes workflow files" \
  test -e "$TARGET/.github/workflows/quality-gates.yml"
t_true "downgrade preserves managed adapter user content" \
  grep -qF "Keep this line." "$TARGET/CLAUDE.md"
t_false "downgrade strips the managed adapter block" \
  grep -qF "agentic-init:begin" "$TARGET/CLAUDE.md"

# --- An update without an explicit profile keeps the recorded one. ---
t_status 0 "update without a profile succeeds" "$CLI" --update "$TARGET"
t_eq "minimal" "$(profile_field)" "implicit update keeps the recorded profile"
t_output_has "Summary: create=0 replace=0" "idempotent update has no writes" \
  "$CLI" --update --dry-run "$TARGET"

t_status 2 "unknown profile is a usage error" \
  "$CLI" --update --profile bogus "$TARGET"

t_summary
