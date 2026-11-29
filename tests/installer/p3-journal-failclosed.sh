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

transaction_file() {
  local t="$1" status="$2" id="$3" commit="${4:-}" manifest_hash="${5:-}"
  mkdir -p "$t/.agentic/backups/B1"
  {
    printf 'schema|1\n'
    printf 'id|%s\n' "$id"
    printf 'status|%s\n' "$status"
    printf 'backup_dir|.agentic/backups/B1\n'
    printf 'backup_dir_existed|0\n'
    printf 'manifest_existed|1\n'
    printf 'state_dir_existed|1\n'
    printf 'hooks_enabled|0\n'
    printf 'commit_hash|%s\n' "$commit"
    printf 'manifest_hash|%s\n' "$manifest_hash"
  } > "$t/.agentic/TRANSACTION"
}

snapshot() {
  local t="$1"
  find "$t" \( -type f -o -type l \) -print 2>/dev/null | LC_ALL=C sort | while IFS= read -r f; do
    rel="${f#$t/}"
    if [[ -L "$f" ]]; then
      printf 'L %s -> %s\n' "$rel" "$(readlink "$f")"
    else
      printf 'F %s %s\n' "$rel" "$(sha256sum "$f" | awk '{print $1}')"
    fi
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

prepare_backups() {
  local t="$1"
  mkdir -p "$t/.agentic/backups/B1" || return 1
  printf 'EXISTING BACKUP\n' > "$t/.agentic/backups/B1/keep.txt"
}

symlink_manifest() {
  local t="$1" mode="$2"
  local manifest="$t/.agentic/manifest.json"
  local target="$t/.agentic/real-manifest"
  [[ -f "$manifest" && ! -L "$manifest" ]] || return 1
  cp "$manifest" "$target" || return 1
  if [[ "$mode" == "mismatch" ]]; then
    printf 'TAMPERED TARGET\n' >> "$target" || return 1
  fi
  rm -f "$manifest" || return 1
  ln -s real-manifest "$manifest" || return 1
}

run_cli() {
  local op="$1" t="$2"
  case "$op" in
    install) "$CLI" "$t" --no-hooks ;;
    update)  "$CLI" "$t" --update --no-hooks ;;
    remove)  "$CLI" "$t" --remove --no-hooks ;;
    recover) "$CLI" "$t" --recover ;;
    status)  "$CLI" "$t" --status ;;
    *) return 2 ;;
  esac
}

# --- Invalid committed journals fail closed across every transaction entry point. ---

run_invalid_case() {
  local label="$1" mutator="$2" op="$3"
  local t="$TMP_BASE/${label}-${op}"
  make_installed "$t" || { t_fail "setup installed target for $label/$op"; return; }
  prepare_backups "$t" || { t_fail "setup backup for $label/$op"; return; }
  journal_header "$t" committed x > "$t/.agentic/TRANSACTION"
  # shellcheck disable=SC2295
  eval "$mutator" >/dev/null 2>&1 || true
  local before after rc output
  before="$(snapshot "$t")"
  output="$(run_cli "$op" "$t" 2>&1)" || rc=$?
  rc=${rc:-0}
  after="$(snapshot "$t")"
  t_eq "6" "$rc" "invalid committed journal: $label + $op exits 6"
  t_eq "$before" "$after" "invalid committed journal: $label + $op performs zero mutation"
  t_true "invalid committed journal: $label + $op preserves journal" test -f "$t/.agentic/TRANSACTION"
  t_true "invalid committed journal: $label + $op preserves manifest" test -f "$t/.agentic/manifest.json"
  t_true "invalid committed journal: $label + $op preserves backup" test -f "$t/.agentic/backups/B1/keep.txt"
  t_true "invalid committed journal: $label + $op preserves user file" grep -qF 'USER CONTENT' "$t/user-file.txt"
}

for op in install update remove recover status; do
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
prepare_backups "$t" || { t_fail "backup for valid committed"; exit 1; }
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
prepare_backups "$t" || { t_fail "backup for valid pending"; exit 1; }
journal_header "$t" applying pending-test > "$t/.agentic/TRANSACTION"
t_output_has "interrupted transaction detected" "valid pending journal: status reports interrupted" "$CLI" "$t" --status
before="$(snapshot "$t")"
t_status 6 "valid pending journal: install refuses before mutation" "$CLI" "$t" --no-hooks
after="$(snapshot "$t")"
t_eq "$before" "$after" "valid pending journal: install no mutation"
t_true "valid pending journal: journal retained" test -f "$t/.agentic/TRANSACTION"

# --- REV-SYMLINKED-MANIFEST-RECOVERY: symlinked manifests fail closed everywhere. ---

run_symlink_case() {
  local label="$1" mode="$2" status="$3" op="$4"
  local t="$TMP_BASE/symlink-${label}-${op}"
  local h rc output before after before_target after_target
  make_installed "$t" || { t_fail "setup symlink case $label/$op"; return; }
  prepare_backups "$t" || { t_fail "backup symlink case $label/$op"; return; }
  h="$(t_hash_file "$t/.agentic/manifest.json")" || { t_fail "hash original manifest $label/$op"; return; }
  symlink_manifest "$t" "$mode" || { t_fail "symlink manifest $label/$op"; return; }
  if [[ "$status" == "committed" ]]; then
    transaction_file "$t" "$status" "symlink-${label}" "$h" "$h" || { t_fail "journal symlink case $label/$op"; return; }
  else
    transaction_file "$t" "$status" "symlink-${label}" "" "" || { t_fail "journal symlink case $label/$op"; return; }
  fi
  before_target="$(t_hash_file "$t/.agentic/real-manifest")"
  before="$(snapshot "$t")"
  output="$(run_cli "$op" "$t" 2>&1)" || rc=$?
  rc=${rc:-0}
  after="$(snapshot "$t")"
  after_target="$(t_hash_file "$t/.agentic/real-manifest")"
  local p="symlinked manifest ($label, $status) + $op"
  t_eq "6" "$rc" "$p exits 6"
  t_eq "$before" "$after" "$p performs zero mutation"
  t_true "$p preserves journal" test -f "$t/.agentic/TRANSACTION"
  t_true "$p preserves symlink" test -L "$t/.agentic/manifest.json"
  t_eq "$before_target" "$after_target" "$p preserves symlink target bytes"
  t_true "$p preserves backup" test -f "$t/.agentic/backups/B1/keep.txt"
  t_true "$p preserves user file" grep -qF 'USER CONTENT' "$t/user-file.txt"
}

for op in install update remove recover status; do
  run_symlink_case match-hash match committed "$op"
  run_symlink_case mismatch-hash mismatch committed "$op"
  run_symlink_case pending-symlink match applying "$op"
done

# Rejected recovery must be repeatable without consuming journal, backups, or symlink data.
t="$TMP_BASE/symlink-repeat"
make_installed "$t" || { t_fail "setup symlink repeat"; exit 1; }
prepare_backups "$t" || { t_fail "backup symlink repeat"; exit 1; }
h="$(t_hash_file "$t/.agentic/manifest.json")"
symlink_manifest "$t" match || { t_fail "symlink repeat target"; exit 1; }
transaction_file "$t" committed symlink-repeat "$h" "$h"
before="$(snapshot "$t")"
before_target="$(t_hash_file "$t/.agentic/real-manifest")"
for attempt in 1 2; do
  t_status 6 "repeated symlink recovery attempt $attempt exits 6" "$CLI" "$t" --recover
  after="$(snapshot "$t")"
  after_target="$(t_hash_file "$t/.agentic/real-manifest")"
  t_eq "$before" "$after" "repeated symlink recovery attempt $attempt performs zero mutation"
  t_eq "$before_target" "$after_target" "repeated symlink recovery attempt $attempt preserves target bytes"
done
t_true "repeated symlink recovery preserves journal" test -f "$t/.agentic/TRANSACTION"
t_true "repeated symlink recovery preserves symlink" test -L "$t/.agentic/manifest.json"
t_true "repeated symlink recovery preserves backup" test -f "$t/.agentic/backups/B1/keep.txt"

# --- Regular manifest behavior is preserved across all CLI paths. ---

run_regular_case() {
  local status="$1" op="$2"
  local t="$TMP_BASE/regular-${status}-${op}"
  local h rc output before after journal_status="$status"
  [[ "$status" == "pending" ]] && journal_status="applying"
  make_installed "$t" || { t_fail "setup regular $status/$op"; return; }
  prepare_backups "$t" || { t_fail "backup regular $status/$op"; return; }
  if [[ "$status" == "committed" ]]; then
    h="$(t_hash_file "$t/.agentic/manifest.json")" || { t_fail "hash regular $status/$op"; return; }
    transaction_file "$t" "$journal_status" "regular-${op}" "$h" "$h" || { t_fail "journal regular $status/$op"; return; }
  else
    transaction_file "$t" "$journal_status" "regular-${op}" "" "" || { t_fail "journal regular $status/$op"; return; }
  fi
  before="$(snapshot "$t")"
  output="$(run_cli "$op" "$t" 2>&1)" || rc=$?
  rc=${rc:-0}
  after="$(snapshot "$t")"
  local p="regular manifest ($status) + $op"
  if [[ "$status" == "pending" && "$op" != "recover" && "$op" != "status" ]]; then
    t_eq "6" "$rc" "$p refuses before mutation"
    t_eq "$before" "$after" "$p performs zero mutation"
    t_true "$p preserves journal" test -f "$t/.agentic/TRANSACTION"
    return
  fi
  t_eq "0" "$rc" "$p succeeds"
  case "$op" in
    status)
      t_eq "$before" "$after" "$p performs no mutation"
      t_true "$p preserves journal" test -f "$t/.agentic/TRANSACTION"
      ;;
    recover|install|update)
      t_false "$p clears stale journal" test -f "$t/.agentic/TRANSACTION"
      t_true "$p preserves regular manifest" test -f "$t/.agentic/manifest.json"
      t_false "$p rejects symlink manifest" test -L "$t/.agentic/manifest.json"
      t_true "$p preserves user file" grep -qF 'USER CONTENT' "$t/user-file.txt"
      ;;
    remove)
      t_false "$p removes installed manifest" test -f "$t/.agentic/manifest.json"
      t_true "$p preserves user file" grep -qF 'USER CONTENT' "$t/user-file.txt"
      ;;
  esac
}

for op in install update remove recover status; do
  run_regular_case committed "$op"
  run_regular_case pending "$op"
done

# Successful pending recovery is idempotent on a second attempt.
t="$TMP_BASE/regular-pending-repeat"
make_installed "$t" || { t_fail "setup regular pending repeat"; exit 1; }
prepare_backups "$t" || { t_fail "backup regular pending repeat"; exit 1; }
journal_header "$t" applying pending-repeat > "$t/.agentic/TRANSACTION"
t_status 0 "regular pending recovery first attempt succeeds" "$CLI" "$t" --recover
t_false "regular pending recovery clears journal" test -f "$t/.agentic/TRANSACTION"
after="$(snapshot "$t")"
t_status 0 "regular pending recovery second attempt is idempotent" "$CLI" "$t" --recover
t_eq "$after" "$(snapshot "$t")" "regular pending recovery second attempt performs no mutation"

printf 'Passed: %d\nFailed: %d\n' "$TEST_PASS" "$TEST_FAIL"
[[ "$TEST_FAIL" -eq 0 ]] || exit 1
exit 0
