#!/usr/bin/env bash
# Regression: invalid committed journals must fail closed before any mutation.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLI="$ROOT/bin/agentic-init"
# shellcheck source=../test-lib.sh
source "$ROOT/tests/test-lib.sh"

TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-failclosed.XXXXXX")" || exit 1
trap 'rm -rf "$TMP_BASE"' EXIT

journal_header() {
  local t="$1" status="$2" id="$3" schema="${4:-1}"
  printf 'schema|%s\n' "$schema"
  printf 'id|%s\n' "$id"
  printf 'status|%s\n' "$status"
  printf 'backup_dir|.agentic/backups/B1\n'
  printf 'backup_dir_existed|0\n'
  printf 'manifest_existed|1\n'
  printf 'state_dir_existed|1\n'
  printf 'hooks_enabled|0\n'
  printf 'commit_hash|\n'
  printf 'manifest_hash|\n'
}

snapshot() {
  local t="$1"
  find "$t" -type f -print 2>/dev/null | LC_ALL=C sort | while IFS= read -r f; do
    printf '%s ' "${f#$t/}"
    sha256sum "$f" | awk '{print $1}'
  done
}

make_installed() {
  local t="$1"
  mkdir -p "$t"
  printf 'USER CONTENT\n' > "$t/user-file.txt"
  bash "$CLI" "$t" --core --no-hooks >/dev/null 2>&1 || return 1
  printf 'USER CONTENT\n' > "$t/user-file.txt"
  return 0
}

# --- Invalid committed journals fail closed across every transaction entry point. ---

run_invalid_case() {
  local label="$1" mutator="$2" op="$3"
  local t="$TMP_BASE/${label}-${op}"
  make_installed "$t" || { t_fail "setup installed target for $label/$op"; return; }
  mkdir -p "$t/.agentic/backups/B1"
  journal_header "$t" committed x > "$t/.agentic/TRANSACTION"
  # shellcheck disable=SC2295
  eval "$mutator" >/dev/null 2>&1 || true
  local before after rc output
  before="$(snapshot "$t")"
  case "$op" in
    install) op_cmd="$CLI $t --no-hooks" ;;
    update)  op_cmd="$CLI $t --update --no-hooks" ;;
    remove)  op_cmd="$CLI $t --remove --no-hooks" ;;
    recover) op_cmd="$CLI $t --recover" ;;
  esac
  rc=0
  output="$(eval "$op_cmd" 2>&1)" || rc=$?
  after="$(snapshot "$t")"
  t_eq "6" "$rc" "invalid committed journal: $label + $op exits 6"
  t_eq "$before" "$after" "invalid committed journal: $label + $op performs zero mutation"
  t_true "invalid committed journal: $label + $op preserves journal" test -f "$t/.agentic/TRANSACTION"
  if [[ -f "$t/.agentic/manifest.json" ]]; then
    t_pass "invalid committed journal: $label + $op preserves manifest"
  else
    t_fail "invalid committed journal: $label + $op preserves manifest"
  fi
  if grep -qF 'USER CONTENT' "$t/user-file.txt" 2>/dev/null; then
    t_pass "invalid committed journal: $label + $op preserves user file"
  else
    t_fail "invalid committed journal: $label + $op preserves user file"
  fi
}

for op in install update remove recover; do
  # Invalid schema + committed status.
  run_invalid_case invalid-schema 'printf "schema|999\n" > "'"$TMP_BASE"'/invalid-schema-'"$op"'/.agentic/TRANSACTION.schema"; { journal_header "'"$TMP_BASE"'/invalid-schema-'"$op"'" committed x 999; } > "'"$TMP_BASE"'/invalid-schema-'"$op"'/.agentic/TRANSACTION"' "$op"

  # Invalid transaction ID + committed status.
  run_invalid_case invalid-id 'journal_header "'"$TMP_BASE"'/invalid-id-'"$op"'" committed "" > "'"$TMP_BASE"'/invalid-id-'"$op"'/.agentic/TRANSACTION"' "$op"

  # Missing required field + committed status.
  run_invalid_case missing-field 'journal_header "'"$TMP_BASE"'/missing-field-'"$op"'" committed x | sed "/^backup_dir|/d" > "'"$TMP_BASE"'/missing-field-'"$op"'/.agentic/TRANSACTION"' "$op"

  # Invalid backup path + committed status.
  run_invalid_case invalid-backup-path 'journal_header "'"$TMP_BASE"'/invalid-backup-path-'"$op"'" committed x | sed "s#backup_dir|.*#backup_dir|../evil#" > "'"$TMP_BASE"'/invalid-backup-path-'"$op"'/.agentic/TRANSACTION"' "$op"

  # Invalid manifest provenance + committed status.
  run_invalid_case invalid-manifest-provenance 'journal_header "'"$TMP_BASE"'/invalid-manifest-provenance-'"$op"'" committed x | sed "s#manifest_hash|.*#manifest_hash|not-a-digest#" > "'"$TMP_BASE"'/invalid-manifest-provenance-'"$op"'/.agentic/TRANSACTION"' "$op"
done

# --- Valid committed journal: not pending; existing committed detection preserved. ---
t="$TMP_BASE/valid-committed"
make_installed "$t" || { t_fail "setup valid committed"; exit 1; }
mkdir -p "$t/.agentic/backups/B1"
current_hash="$(t_hash_file "$t/.agentic/manifest.json")"
{
  printf 'schema|1\n'
  printf 'id|committed-test\n'
  printf 'status|committed\n'
  printf 'backup_dir|.agentic/backups/B1\n'
  printf 'backup_dir_existed|0\n'
  printf 'manifest_existed|1\n'
  printf 'state_dir_existed|1\n'
  printf 'hooks_enabled|0\n'
  printf 'commit_hash|%s\n' "$current_hash"
  printf 'manifest_hash|%s\n' "$current_hash"
} > "$t/.agentic/TRANSACTION"
before="$(snapshot "$t")"
t_status 0 "valid committed journal: status succeeds" "$CLI" "$t" --status
after="$(snapshot "$t")"
t_eq "$before" "$after" "valid committed journal: status performs no mutation"
# Recovery on a valid committed journal clears only the journal.
t_status 0 "valid committed journal: recover succeeds" "$CLI" "$t" --recover
t_false "valid committed journal: recover clears journal" test -f "$t/.agentic/TRANSACTION"
t_true "valid committed journal: manifest retained" test -f "$t/.agentic/manifest.json"
t_true "valid committed journal: user file retained" test -f "$t/user-file.txt"

# --- Valid pending journal remains pending; recovery path not weakened. ---
t="$TMP_BASE/valid-pending"
make_installed "$t" || { t_fail "setup valid pending"; exit 1; }
mkdir -p "$t/.agentic/backups/B1"
journal_header "$t" applying pending-test > "$t/.agentic/TRANSACTION"
t_output_has "interrupted transaction detected" "valid pending journal: status reports interrupted" "$CLI" "$t" --status
before="$(snapshot "$t")"
t_status 6 "valid pending journal: install refuses before mutation" "$CLI" "$t" --no-hooks
after="$(snapshot "$t")"
t_eq "$before" "$after" "valid pending journal: install no mutation"
t_true "valid pending journal: journal retained" test -f "$t/.agentic/TRANSACTION"

printf 'Passed: %d\nFailed: %d\n' "$TEST_PASS" "$TEST_FAIL"
[[ "$TEST_FAIL" -eq 0 ]] || exit 1
exit 0