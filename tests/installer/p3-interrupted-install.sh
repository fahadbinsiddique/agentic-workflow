#!/usr/bin/env bash
# P3 crash-safety gate: SIGKILL during apply leaves a detectable transaction,
# recovery is safe, and an atomic manifest commit is never rolled back.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-interrupted.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

# This helper is killed with SIGKILL from inside a function call. No signal
# trap is involved: the persistent journal is the only recovery evidence.
cat > "$TMP_BASE/kill-install.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT="$1"
TARGET="$2"
MODE="$3"
KILL_INDEX="${4:-0}"
PROFILE="${5:-core}"
SKILLS_CSV="${6:-}"
for lib in common validator profiles backup manifest render merge hooks integrations detector journal installer skills; do
  # shellcheck source=/dev/null
  source "$ROOT/lib/$lib.sh" || exit 1
done
HOOKS_ENABLED=0
_write_count=0
# Re-installing into an existing fixture changes rendered dates; --force keeps
# those expected conflicts from hiding the state/orphan write being tested.
FORCE=0
[[ "$MODE" == "state" || "$MODE" == "orphan-strip" || "$MODE" == "replace" ]] && FORCE=1
# ai_write_dest and state/orphan writes use the external cp command. Wrappering
# cp lets the helper kill the process at an exact write without changing the
# production function under test.
cp() {
  local should_kill=0 arg last="" rc
  # Planning also uses cp to stage rendered files; count only copies made
  # after the persistent transaction journal has been published.
  [[ -f "$TARGET/.agentic/TRANSACTION" ]] || { command cp "$@"; return $?; }
  for arg in "$@"; do last="$arg"; done
  case "$MODE" in
    write)
      _write_count=$((_write_count + 1))
      if (( _write_count == KILL_INDEX )); then
        printf 'kill-point: write %d\n' "$KILL_INDEX" >&2
        kill -KILL $$
      fi
      ;;
    state)
      [[ "$last" == "$TARGET/.agentic/SKILLS.md" ]] && should_kill=1
      ;;
    orphan-strip)
      [[ "$last" == "$TARGET/CLAUDE.md" ]] && should_kill=1
      ;;
    replace)
      [[ "$last" == "$TARGET/AGENTS.md" ]] && should_kill=1
      ;;
  esac
  command cp "$@"
  rc=$?
  if (( should_kill )); then
    case "$MODE" in
      state) printf 'kill-point: skills state write\n' >&2 ;;
      orphan-strip) printf 'kill-point: orphan strip write\n' >&2 ;;
      replace) printf 'kill-point: managed destination write\n' >&2 ;;
    esac
    kill -KILL $$
  fi
  return $rc
}
if [[ "$MODE" == "commit" ]]; then
  ai_journal_remove() {
    printf 'kill-point: after atomic manifest commit\n' >&2
    kill -KILL $$
  }
fi
ai_install "$ROOT" "$TARGET" "$PROFILE" 0.1.0-dev 2026-11-25 "" "$FORCE" 0 "$SKILLS_CSV"
EOF
chmod +x "$TMP_BASE/kill-install.sh"

# Recovery helper with an injected copy failure. Only copies whose source is
# an original backup fail, so the restore path is exercised without changing
# production code.
cat > "$TMP_BASE/fail-restore.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT="$1"
TARGET="$2"
for lib in common validator profiles backup manifest render merge hooks integrations detector journal installer skills; do
  # shellcheck source=/dev/null
  source "$ROOT/lib/$lib.sh" || exit 1
done
cp() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      "$TARGET"/.agentic/backups/*)
        printf 'injected restore failure for %s\n' "$arg" >&2
        return 1
        ;;
    esac
  done
  command cp "$@"
}
ai_transaction_recover "$TARGET"
EOF
chmod +x "$TMP_BASE/fail-restore.sh"

# Direct helper for R7: restore one backup while the old predictable temporary
# filename is already occupied by a user file. The generated mktemp path is
# recorded so the test can prove that only that file is cleaned up.
cat > "$TMP_BASE/restore-preexisting.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT="$1"
TARGET="$2"
DST="$3"
BACKUP_REL="$4"
BACKUP_HASH="$5"
TMP_RECORD="$6"
OLD_RECORD="$7"
for lib in common validator profiles backup manifest render merge hooks integrations detector journal installer skills; do
  # shellcheck source=/dev/null
  source "$ROOT/lib/$lib.sh" || exit 1
done
dest_dir="$(dirname "$TARGET/$DST")"
mkdir -p "$dest_dir" || exit 1
old_tmp="$dest_dir/.agentic-recovery.$$"
printf 'PRE-EXISTING USER FILE\n' > "$old_tmp" || exit 1
printf '%s\n' "$old_tmp" > "$OLD_RECORD" || exit 1
mktemp() {
  local template="$1" path
  path="$(command mktemp "$template")" || return 1
  printf '%s\n' "$path" > "$TMP_RECORD"
  printf '%s\n' "$path"
}
ai_recovery_restore_backup "$TARGET" "$DST" "$TARGET/$BACKUP_REL" "$BACKUP_HASH"
EOF
chmod +x "$TMP_BASE/restore-preexisting.sh"

file_count() {
  find "$1" -type f 2>/dev/null | wc -l | tr -d ' '
}

# --- SIGKILL mid-apply leaves a journal and blocks further installs. ---
MID_TARGET="$TMP_BASE/mid-apply"
mkdir -p "$MID_TARGET"
mid_output="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$MID_TARGET" write 5 2>&1)"
mid_rc=$?
t_eq "137" "$mid_rc" "SIGKILL during apply is observed"
if [[ "$mid_output" == *"kill-point: write 5"* ]]; then
  t_pass "kill point was reached"
else
  t_fail "kill point was reached (output: $mid_output)"
fi
if [[ -f "$MID_TARGET/.agentic/TRANSACTION" ]]; then
  t_pass "interrupted install leaves a persistent transaction journal"
else
  t_fail "interrupted install leaves a persistent transaction journal"
fi
if (( $(file_count "$MID_TARGET") > 0 )); then
  t_pass "interrupted install leaves detectable partial files"
else
  t_fail "interrupted install leaves detectable partial files"
fi
mid_status="$("$CLI" --status "$MID_TARGET" 2>&1)"
if [[ "$mid_status" == *"interrupted transaction detected"* ]]; then
  t_pass "--status reports the interrupted transaction"
else
  t_fail "--status reports the interrupted transaction (output: $mid_status)"
fi
mid_blocked="$("$CLI" "$MID_TARGET" --no-hooks 2>&1)"
mid_blocked_rc=$?
t_eq "6" "$mid_blocked_rc" "install refuses to run over an interrupted transaction"
if [[ "$mid_blocked" == *"run agentic-init --recover"* ]]; then
  t_pass "blocked install names the recovery action"
else
  t_fail "blocked install names the recovery action (output: $mid_blocked)"
fi

mid_recover="$("$CLI" --recover "$MID_TARGET" 2>&1)"
mid_recover_rc=$?
t_eq "0" "$mid_recover_rc" "recovery of an interrupted fresh install succeeds"
if [[ "$mid_recover" == *"rollback complete"* ]]; then
  t_pass "recovery reports a completed rollback"
else
  t_fail "recovery reports a completed rollback (output: $mid_recover)"
fi
if [[ -e "$MID_TARGET/.agentic" ]]; then
  t_fail "recovery removes framework state created by the interrupted install"
else
  t_pass "recovery removes framework state created by the interrupted install"
fi
t_eq "0" "$(file_count "$MID_TARGET")" "recovery removes every partial framework file"
t_status 0 "target is installable after recovery" "$CLI" "$MID_TARGET" --no-hooks >/dev/null

# --- Recovery preserves a file modified after the interruption. ---
MOD_TARGET="$TMP_BASE/modified-partial"
mkdir -p "$MOD_TARGET"
mod_output="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$MOD_TARGET" write 5 2>&1)"
t_eq "137" "$?" "second kill point is observed"
if [[ -f "$MOD_TARGET/AGENTS.md" ]]; then
  printf '\nUSER EDIT AFTER INTERRUPTION\n' >> "$MOD_TARGET/AGENTS.md"
  t_pass "fixture user edit applied to a partial file"
else
  t_fail "fixture user edit applied to a partial file"
fi
mod_recover="$("$CLI" --recover "$MOD_TARGET" 2>&1)"
t_eq "0" "$?" "recovery with a modified partial file succeeds"
if [[ "$mod_recover" == *"preserving unmatched file"* ]]; then
  t_pass "recovery warns before preserving a modified partial file"
else
  t_fail "recovery warns before preserving a modified partial file (output: $mod_recover)"
fi
if grep -qF 'USER EDIT AFTER INTERRUPTION' "$MOD_TARGET/AGENTS.md" 2>/dev/null; then
  t_pass "recovery preserves the user-modified partial file"
else
  t_fail "recovery preserves the user-modified partial file"
fi
if [[ -f "$MOD_TARGET/.agentic/manifest.json" ]]; then
  t_fail "recovery leaves no manifest for a rolled-back install"
else
  t_pass "recovery leaves no manifest for a rolled-back install"
fi

# --- SIGKILL after the atomic manifest commit keeps the committed install. ---
COMMIT_TARGET="$TMP_BASE/after-commit"
mkdir -p "$COMMIT_TARGET"
commit_output="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$COMMIT_TARGET" commit 2>&1)"
commit_rc=$?
t_eq "137" "$commit_rc" "SIGKILL after commit is observed"
if [[ "$commit_output" == *"kill-point: after atomic manifest commit"* ]]; then
  t_pass "post-commit kill point was reached"
else
  t_fail "post-commit kill point was reached (output: $commit_output)"
fi
if [[ -f "$COMMIT_TARGET/.agentic/manifest.json" ]]; then
  t_pass "atomic manifest commit survives SIGKILL"
else
  t_fail "atomic manifest commit survives SIGKILL"
fi
if [[ -f "$COMMIT_TARGET/.agentic/TRANSACTION" ]]; then
  t_pass "journal remains until recovery after a post-commit SIGKILL"
else
  t_fail "journal remains until recovery after a post-commit SIGKILL"
fi
commit_status="$("$CLI" --status "$COMMIT_TARGET" 2>&1)"
if [[ "$commit_status" == *"installed (framework"* ]]; then
  t_pass "--status classifies a committed transaction as installed"
else
  t_fail "--status classifies a committed transaction as installed (output: $commit_status)"
fi
commit_recover="$("$CLI" --recover "$COMMIT_TARGET" 2>&1)"
t_eq "0" "$?" "recovery of a committed transaction succeeds"
if [[ "$commit_recover" == *"atomically committed"* ]]; then
  t_pass "recovery recognizes the manifest digest as commit proof"
else
  t_fail "recovery recognizes the manifest digest as commit proof (output: $commit_recover)"
fi
if [[ -e "$COMMIT_TARGET/.agentic/TRANSACTION" ]]; then
  t_fail "recovery clears the committed journal"
else
  t_pass "recovery clears the committed journal"
fi
if [[ -f "$COMMIT_TARGET/AGENTS.md" && -f "$COMMIT_TARGET/.agentic/manifest.json" ]]; then
  t_pass "committed installation remains intact after recovery"
else
  t_fail "committed installation remains intact after recovery"
fi

# --- A journal write killed before publication is safely cleared. ---
TMP_ONLY_TARGET="$TMP_BASE/journal-write-interrupted"
mkdir -p "$TMP_ONLY_TARGET/.agentic"
printf 'schema|1\n' > "$TMP_ONLY_TARGET/.agentic/.TRANSACTION.tmp.99999"
tmp_only_recover="$("$CLI" --recover "$TMP_ONLY_TARGET" 2>&1)"
t_eq "0" "$?" "recovery clears an unpublished journal"
if [[ "$tmp_only_recover" == *"no apply had started"* ]]; then
  t_pass "unpublished journal recovery states that no apply started"
else
  t_fail "unpublished journal recovery states that no apply started (output: $tmp_only_recover)"
fi
if find "$TMP_ONLY_TARGET/.agentic" -maxdepth 1 -type f -name '.TRANSACTION.tmp.*' -print -quit 2>/dev/null | grep -q .; then
  t_fail "unpublished journal temp file is removed"
else
  t_pass "unpublished journal temp file is removed"
fi

# --- Malicious journals fail closed before any mutation. ---
journal_header() {
  printf 'schema|1\n'
  printf 'id|%s\n' "$1"
  printf 'status|applying\n'
  printf 'backup_dir|%s\n' "$2"
  printf 'backup_dir_existed|%s\n' "$3"
  printf 'manifest_existed|0\n'
  printf 'state_dir_existed|%s\n' "$4"
  printf 'hooks_enabled|%s\n' "$5"
  printf 'commit_hash|\n'
}

assert_refused() {
  local target="$1" output="$2" rc="$3" needle="$4" label="$5"
  t_eq "6" "$rc" "$label"
  if [[ "$output" == *"$needle"* ]]; then
    t_pass "$label names the rejected field"
  else
    t_fail "$label names the rejected field (output: $output)"
  fi
  if [[ -f "$target/.agentic/TRANSACTION" ]]; then
    t_pass "$label preserves the journal for inspection"
  else
    t_fail "$label preserves the journal for inspection"
  fi
}

MAL_DST_TARGET="$TMP_BASE/malicious-dst"
mkdir -p "$MAL_DST_TARGET/.agentic" "$TMP_BASE/outside-dst"
printf 'DO NOT DELETE\n' > "$TMP_BASE/outside-dst/victim.txt"
dst_hash="$(t_hash_file "$TMP_BASE/outside-dst/victim.txt")"
{
  journal_header malicious-dst .agentic/backups/test 1 1 0
  printf 'PLAN|CREATE|../outside-dst/victim.txt|%s|-\n' "$dst_hash"
} > "$MAL_DST_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_DST_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_DST_TARGET" "$mal_output" "$mal_rc" \
  "unsafe journal path '../outside-dst/victim.txt'" "traversing CREATE path is refused"
if grep -qF 'DO NOT DELETE' "$TMP_BASE/outside-dst/victim.txt" 2>/dev/null; then
  t_pass "traversing CREATE path leaves the outside file intact"
else
  t_fail "traversing CREATE path leaves the outside file intact"
fi

MAL_BACKUP_TARGET="$TMP_BASE/malicious-backup"
mkdir -p "$MAL_BACKUP_TARGET/.agentic"
printf 'KEEP BACKUP VICTIM\n' > "$TMP_BASE/outside-backup.txt"
backup_victim_hash="$(t_hash_file "$TMP_BASE/outside-backup.txt")"
{
  journal_header malicious-backup .agentic/backups/test 1 1 0
  printf 'PLAN|REPLACE|AGENTS.md|%s|../outside-backup.txt\n' "$backup_victim_hash"
} > "$MAL_BACKUP_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_BACKUP_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_BACKUP_TARGET" "$mal_output" "$mal_rc" \
  "unsafe journal backup path '../outside-backup.txt'" "external REPLACE backup is refused"
if grep -qF 'KEEP BACKUP VICTIM' "$TMP_BASE/outside-backup.txt" 2>/dev/null; then
  t_pass "external REPLACE backup leaves the outside file intact"
else
  t_fail "external REPLACE backup leaves the outside file intact"
fi

MAL_BACKUP_DIR_TARGET="$TMP_BASE/malicious-backup-dir"
mkdir -p "$MAL_BACKUP_DIR_TARGET/.agentic" "$TMP_BASE/sentinel"
printf 'SENTINEL\n' > "$TMP_BASE/sentinel/keep.txt"
{
  journal_header malicious-backup-dir '.agentic/backups/../../../sentinel' 0 1 0
} > "$MAL_BACKUP_DIR_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_BACKUP_DIR_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_BACKUP_DIR_TARGET" "$mal_output" "$mal_rc" \
  "unsafe backup_dir" "traversing backup_dir is refused"
if grep -qF 'SENTINEL' "$TMP_BASE/sentinel/keep.txt" 2>/dev/null; then
  t_pass "traversing backup_dir leaves the sentinel intact"
else
  t_fail "traversing backup_dir leaves the sentinel intact"
fi

MAL_SYMLINK_TARGET="$TMP_BASE/malicious-symlink"
mkdir -p "$MAL_SYMLINK_TARGET/.agentic/backups/test" "$TMP_BASE/outside-symlink"
printf 'KEEP SYMLINK VICTIM\n' > "$TMP_BASE/outside-symlink/victim.txt"
ln -s "$TMP_BASE/outside-symlink" "$MAL_SYMLINK_TARGET/.agentic/backups/test/link"
symlink_victim_hash="$(t_hash_file "$TMP_BASE/outside-symlink/victim.txt")"
{
  journal_header malicious-symlink .agentic/backups/test 1 1 0
  printf 'PLAN|REPLACE|AGENTS.md|%s|.agentic/backups/test/link/victim.txt\n' "$symlink_victim_hash"
} > "$MAL_SYMLINK_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_SYMLINK_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_SYMLINK_TARGET" "$mal_output" "$mal_rc" \
  "unsafe journal backup path" "symlinked backup path is refused"
if grep -qF 'KEEP SYMLINK VICTIM' "$TMP_BASE/outside-symlink/victim.txt" 2>/dev/null; then
  t_pass "symlinked backup path leaves the outside file intact"
else
  t_fail "symlinked backup path leaves the outside file intact"
fi

MAL_HOOK_TARGET="$TMP_BASE/malicious-hook"
mkdir -p "$MAL_HOOK_TARGET/.agentic"
printf 'KEEP HOOK VICTIM\n' > "$TMP_BASE/outside-hook.txt"
hook_victim_hash="$(t_hash_file "$TMP_BASE/outside-hook.txt")"
{
  journal_header malicious-hook .agentic/backups/test 1 1 1
  printf 'HOOKSOURCE|../outside-hook.txt|%s\n' "$hook_victim_hash"
} > "$MAL_HOOK_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_HOOK_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_HOOK_TARGET" "$mal_output" "$mal_rc" \
  "unsafe journal hook name" "traversing hook name is refused"
if grep -qF 'KEEP HOOK VICTIM' "$TMP_BASE/outside-hook.txt" 2>/dev/null; then
  t_pass "traversing hook name leaves the outside file intact"
else
  t_fail "traversing hook name leaves the outside file intact"
fi

MAL_STATE_TARGET="$TMP_BASE/malicious-state"
mkdir -p "$MAL_STATE_TARGET/.agentic"
printf 'KEEP STATE VICTIM\n' > "$TMP_BASE/outside-state.txt"
{
  journal_header malicious-state .agentic/backups/test 1 1 0
  printf 'STATE|SKILLS|../outside-state.txt|0|-\n'
} > "$MAL_STATE_TARGET/.agentic/TRANSACTION"
mal_output="$("$CLI" --recover "$MAL_STATE_TARGET" 2>&1)"
mal_rc=$?
assert_refused "$MAL_STATE_TARGET" "$mal_output" "$mal_rc" \
  "unsafe state backup path" "external state backup is refused"
if grep -qF 'KEEP STATE VICTIM' "$TMP_BASE/outside-state.txt" 2>/dev/null; then
  t_pass "external state backup leaves the outside file intact"
else
  t_fail "external state backup leaves the outside file intact"
fi

# --- A user-modified state file survives interrupted-state recovery. ---
STATE_MOD_TARGET="$TMP_BASE/state-modified"
mkdir -p "$STATE_MOD_TARGET"
t_status 0 "fixture install with one skill" "$CLI" "$STATE_MOD_TARGET" \
  --no-hooks --skills backend-api >/dev/null
t_true "initial skills state exists" test -f "$STATE_MOD_TARGET/.agentic/SKILLS.md"
state_out="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$STATE_MOD_TARGET" \
  state 0 core backend-api,debugging 2>&1)"
t_eq "137" "$?" "SIGKILL after skills state write is observed"
if [[ "$state_out" == *"kill-point: skills state write"* ]]; then
  t_pass "skills state kill point was reached"
else
  t_fail "skills state kill point was reached (output: $state_out)"
fi
state_backup_rel="$(awk -F'|' '$1 == "STATE" && $2 == "SKILLS" {print $3; exit}' \
  "$STATE_MOD_TARGET/.agentic/TRANSACTION")"
t_true "modified state has a recorded backup" test -n "$state_backup_rel"
t_true "state backup exists before recovery" test -f "$STATE_MOD_TARGET/$state_backup_rel"
state_recorded_digest="$(awk -F'|' '$1 == "STATE" && $2 == "SKILLS" {print $6; exit}' \
  "$STATE_MOD_TARGET/.agentic/TRANSACTION")"
t_eq "$(t_hash_file "$STATE_MOD_TARGET/$state_backup_rel")" "$state_recorded_digest" \
  "state journal records the original backup digest"
printf '\nUSER STATE EDIT\n' >> "$STATE_MOD_TARGET/.agentic/SKILLS.md"
state_recover="$("$CLI" --recover "$STATE_MOD_TARGET" 2>&1)"
t_eq "0" "$?" "recovery with a modified existing state file succeeds"
if [[ "$state_recover" == *"preserving user-modified state file"* ]]; then
  t_pass "recovery warns before preserving a modified state file"
else
  t_fail "recovery warns before preserving a modified state file (output: $state_recover)"
fi
if grep -qF 'USER STATE EDIT' "$STATE_MOD_TARGET/.agentic/SKILLS.md" 2>/dev/null; then
  t_pass "post-interruption state edit survives recovery"
else
  t_fail "post-interruption state edit survives recovery"
fi
if grep -qF 'debugging' "$STATE_MOD_TARGET/.agentic/SKILLS.md" 2>/dev/null; then
  t_pass "recovery does not overwrite state with the pre-apply backup"
else
  t_fail "recovery does not overwrite state with the pre-apply backup"
fi
t_true "original state backup remains after recovery" \
  test -f "$STATE_MOD_TARGET/$state_backup_rel"
t_true "rolled-back state recovery keeps the pre-existing manifest" \
  test -f "$STATE_MOD_TARGET/.agentic/manifest.json"

STATE_CREATED_TARGET="$TMP_BASE/state-created"
mkdir -p "$STATE_CREATED_TARGET"
state_out="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$STATE_CREATED_TARGET" \
  state 0 core backend-api 2>&1)"
t_eq "137" "$?" "SIGKILL after created state write is observed"
if [[ "$state_out" == *"kill-point: skills state write"* ]]; then
  t_pass "created state kill point was reached"
else
  t_fail "created state kill point was reached (output: $state_out)"
fi
printf '\nUSER STATE EDIT\n' >> "$STATE_CREATED_TARGET/.agentic/SKILLS.md"
state_recover="$("$CLI" --recover "$STATE_CREATED_TARGET" 2>&1)"
t_eq "0" "$?" "recovery with a modified created state file succeeds"
if [[ "$state_recover" == *"preserving user-modified state file"* ]]; then
  t_pass "recovery warns before preserving a modified created state file"
else
  t_fail "recovery warns before preserving a modified created state file (output: $state_recover)"
fi
if grep -qF 'USER STATE EDIT' "$STATE_CREATED_TARGET/.agentic/SKILLS.md" 2>/dev/null; then
  t_pass "modified created state file is not deleted"
else
  t_fail "modified created state file is not deleted"
fi
if grep -qF 'backend-api' "$STATE_CREATED_TARGET/.agentic/SKILLS.md" 2>/dev/null; then
  t_pass "preserved created state file retains generated content"
else
  t_fail "preserved created state file retains generated content"
fi

# --- Interrupted ORPHAN_STRIP recovery uses the recorded post-strip hash. ---
setup_orphan_fixture() {
  local target="$1"
  mkdir -p "$target"
  printf '# Local header\n\nKeep this line.\n' > "$target/CLAUDE.md"
  t_status 0 "orphan fixture install: $(basename "$target")" \
    "$CLI" "$target" --full --no-hooks >/dev/null
}

ORPHAN_CLEAN_TARGET="$TMP_BASE/orphan-strip-clean"
setup_orphan_fixture "$ORPHAN_CLEAN_TARGET"
if grep -qF 'agentic-init:begin' "$ORPHAN_CLEAN_TARGET/CLAUDE.md" 2>/dev/null; then
  t_pass "orphan fixture starts with its managed block"
else
  t_fail "orphan fixture starts with its managed block"
fi
orphan_out="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$ORPHAN_CLEAN_TARGET" \
  orphan-strip 0 minimal 2>&1)"
t_eq "137" "$?" "SIGKILL during orphan strip is observed"
if [[ "$orphan_out" == *"kill-point: orphan strip write"* ]]; then
  t_pass "orphan strip kill point was reached"
else
  t_fail "orphan strip kill point was reached (output: $orphan_out)"
fi
strip_journal="$ORPHAN_CLEAN_TARGET/.agentic/TRANSACTION"
strip_hash="$(sed -n 's/^PLAN|ORPHAN_STRIP|CLAUDE.md|\([^|]*\)|.*/\1/p' "$strip_journal" 2>/dev/null)"
if [[ "$strip_hash" =~ ^[0-9a-f]{64}$ ]]; then
  t_pass "ORPHAN_STRIP journal records the post-strip hash"
else
  t_fail "ORPHAN_STRIP journal records the post-strip hash (got '$strip_hash')"
fi
if grep -qF 'agentic-init:begin' "$ORPHAN_CLEAN_TARGET/CLAUDE.md" 2>/dev/null; then
  t_fail "orphan strip was reached before the kill"
else
  t_pass "orphan strip was reached before the kill"
fi
orphan_recover="$("$CLI" --recover "$ORPHAN_CLEAN_TARGET" 2>&1)"
t_eq "0" "$?" "unmodified interrupted orphan strip recovers"
if grep -qF 'agentic-init:begin' "$ORPHAN_CLEAN_TARGET/CLAUDE.md" 2>/dev/null; then
  t_pass "unmodified orphan strip restores the managed block"
else
  t_fail "unmodified orphan strip restores the managed block"
fi
if grep -qF 'Keep this line.' "$ORPHAN_CLEAN_TARGET/CLAUDE.md" 2>/dev/null; then
  t_pass "unmodified orphan strip keeps user content"
else
  t_fail "unmodified orphan strip keeps user content"
fi
if [[ -f "$strip_journal" ]]; then
  t_fail "orphan strip recovery clears its journal"
else
  t_pass "orphan strip recovery clears its journal"
fi

ORPHAN_MOD_TARGET="$TMP_BASE/orphan-strip-modified"
setup_orphan_fixture "$ORPHAN_MOD_TARGET"
orphan_out="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$ORPHAN_MOD_TARGET" \
  orphan-strip 0 minimal 2>&1)"
t_eq "137" "$?" "SIGKILL during modified orphan strip is observed"
if [[ "$orphan_out" == *"kill-point: orphan strip write"* ]]; then
  t_pass "modified orphan strip kill point was reached"
else
  t_fail "modified orphan strip kill point was reached (output: $orphan_out)"
fi
orphan_mod_backup_rel="$(awk -F'|' '$1 == "PLAN" && $2 == "ORPHAN_STRIP" && $3 == "CLAUDE.md" {print $5; exit}' \
  "$ORPHAN_MOD_TARGET/.agentic/TRANSACTION")"
t_true "modified orphan strip has a recorded backup" test -n "$orphan_mod_backup_rel"
t_true "orphan strip backup exists before recovery" \
  test -f "$ORPHAN_MOD_TARGET/$orphan_mod_backup_rel"
orphan_mod_recorded_digest="$(awk -F'|' '$1 == "PLAN" && $2 == "ORPHAN_STRIP" && $3 == "CLAUDE.md" {print $6; exit}' \
  "$ORPHAN_MOD_TARGET/.agentic/TRANSACTION")"
t_eq "$(t_hash_file "$ORPHAN_MOD_TARGET/$orphan_mod_backup_rel")" "$orphan_mod_recorded_digest" \
  "ORPHAN_STRIP journal records the original backup digest"
printf '\nUSER ORPHAN EDIT\n' >> "$ORPHAN_MOD_TARGET/CLAUDE.md"
orphan_recover="$("$CLI" --recover "$ORPHAN_MOD_TARGET" 2>&1)"
t_eq "0" "$?" "recovery with a modified orphan strip succeeds"
if [[ "$orphan_recover" == *"preserving user-modified file after interrupted orphan strip"* ]]; then
  t_pass "recovery warns before preserving a modified orphan strip"
else
  t_fail "recovery warns before preserving a modified orphan strip (output: $orphan_recover)"
fi
if grep -qF 'USER ORPHAN EDIT' "$ORPHAN_MOD_TARGET/CLAUDE.md" 2>/dev/null; then
  t_pass "post-interruption orphan edit survives recovery"
else
  t_fail "post-interruption orphan edit survives recovery"
fi
if grep -qF 'agentic-init:begin' "$ORPHAN_MOD_TARGET/CLAUDE.md" 2>/dev/null; then
  t_fail "modified orphan strip is not overwritten with its backup"
else
  t_pass "modified orphan strip is not overwritten with its backup"
fi
t_true "original orphan strip backup remains after recovery" \
  test -f "$ORPHAN_MOD_TARGET/$orphan_mod_backup_rel"

# --- R4: backups survive preservation, restore failure, and retries. ---
LAST_BACKUP_REL=""
setup_replace_fixture() {
  local target="$1" out
  mkdir -p "$target"
  printf 'ORIGINAL USER CONTENT\n' > "$target/AGENTS.md"
  out="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$target" replace 0 core 2>&1)"
  t_eq "137" "$?" "SIGKILL after managed destination write is observed ($(basename "$target"))"
  if [[ "$out" == *"kill-point: managed destination write"* ]]; then
    t_pass "managed destination kill point was reached ($(basename "$target"))"
  else
    t_fail "managed destination kill point was reached ($(basename "$target")) (output: $out)"
  fi
  LAST_BACKUP_REL="$(awk -F'|' '$1 == "PLAN" && $2 == "REPLACE" && $3 == "AGENTS.md" {print $5; exit}' \
    "$target/.agentic/TRANSACTION")"
}

REPLACE_USER_TARGET="$TMP_BASE/replace-user-modified"
setup_replace_fixture "$REPLACE_USER_TARGET"
user_backup_rel="$LAST_BACKUP_REL"
t_true "interrupted replace records an original backup" test -n "$user_backup_rel"
t_true "original replace backup exists before recovery" \
  test -f "$REPLACE_USER_TARGET/$user_backup_rel"
user_recorded_digest="$(awk -F'|' '$1 == "PLAN" && $2 == "REPLACE" && $3 == "AGENTS.md" {print $6; exit}' \
  "$REPLACE_USER_TARGET/.agentic/TRANSACTION")"
t_eq "$(t_hash_file "$REPLACE_USER_TARGET/$user_backup_rel")" "$user_recorded_digest" \
  "REPLACE journal records the original backup digest"
printf '\nUSER EDIT AFTER INTERRUPTION\n' >> "$REPLACE_USER_TARGET/AGENTS.md"
user_recover="$("$CLI" --recover "$REPLACE_USER_TARGET" 2>&1)"
t_eq "0" "$?" "recovery with a modified replace target succeeds"
if grep -qF 'USER EDIT AFTER INTERRUPTION' "$REPLACE_USER_TARGET/AGENTS.md" 2>/dev/null; then
  t_pass "user-modified replace target survives recovery"
else
  t_fail "user-modified replace target survives recovery"
fi
if grep -qF 'ORIGINAL USER CONTENT' "$REPLACE_USER_TARGET/$user_backup_rel" 2>/dev/null; then
  t_pass "original replace backup retains the pre-transaction bytes"
else
  t_fail "original replace backup retains the pre-transaction bytes"
fi
t_true "original replace backup remains after user file is preserved" \
  test -f "$REPLACE_USER_TARGET/$user_backup_rel"
if [[ "$user_recover" == *"preserved user files and their backups"* ]]; then
  t_pass "preserved backup is reported accurately"
else
  t_fail "preserved backup is reported accurately (output: $user_recover)"
fi

REPLACE_CLEAN_TARGET="$TMP_BASE/replace-clean"
setup_replace_fixture "$REPLACE_CLEAN_TARGET"
clean_backup_rel="$LAST_BACKUP_REL"
clean_expected_hash="$(t_hash_file "$REPLACE_CLEAN_TARGET/$clean_backup_rel")"
clean_recover="$("$CLI" --recover "$REPLACE_CLEAN_TARGET" 2>&1)"
t_eq "0" "$?" "unmodified interrupted replace recovers"
if [[ "$clean_recover" == *"rollback complete"* && "$clean_recover" != *"recovery incomplete"* ]]; then
  t_pass "successful recovery reports a completed rollback"
else
  t_fail "successful recovery reports a completed rollback (output: $clean_recover)"
fi
clean_restored_hash="$(t_hash_file "$REPLACE_CLEAN_TARGET/AGENTS.md")"
t_eq "$clean_expected_hash" "$clean_restored_hash" \
  "successful recovery verifies restored content before deleting backup"
t_false "verified replace backup is removed" \
  test -f "$REPLACE_CLEAN_TARGET/$clean_backup_rel"
t_false "successful replace recovery clears its journal" \
  test -f "$REPLACE_CLEAN_TARGET/.agentic/TRANSACTION"

REPLACE_FAIL_TARGET="$TMP_BASE/replace-restore-failure"
setup_replace_fixture "$REPLACE_FAIL_TARGET"
fail_backup_rel="$LAST_BACKUP_REL"
fail_expected_hash="$(t_hash_file "$REPLACE_FAIL_TARGET/$fail_backup_rel")"
fail_out="$(bash "$TMP_BASE/fail-restore.sh" "$ROOT" "$REPLACE_FAIL_TARGET" 2>&1)"
fail_rc=$?
t_true "restore failure returns a nonzero status" test "$fail_rc" -ne 0
if [[ "$fail_out" == *"could not restore and verify"* ]]; then
  t_pass "restore failure is named in recovery output"
else
  t_fail "restore failure is named in recovery output (output: $fail_out)"
fi
if [[ "$fail_out" == *"recovery incomplete"* ]]; then
  t_pass "restore failure is reported as incomplete recovery"
else
  t_fail "restore failure is reported as incomplete recovery (output: $fail_out)"
fi
t_true "failed restore preserves the original backup" \
  test -f "$REPLACE_FAIL_TARGET/$fail_backup_rel"
t_true "failed restore preserves the transaction journal" \
  test -f "$REPLACE_FAIL_TARGET/.agentic/TRANSACTION"
t_true "failed restore preserves the backup directory" \
  test -d "$REPLACE_FAIL_TARGET/$(dirname "$fail_backup_rel")"
if [[ "$fail_out" == *"preserving backup directory"* ]]; then
  t_pass "incomplete recovery warns that the backup directory is preserved"
else
  t_fail "incomplete recovery warns that the backup directory is preserved (output: $fail_out)"
fi

retry_out="$("$CLI" --recover "$REPLACE_FAIL_TARGET" 2>&1)"
t_eq "0" "$?" "repeated recovery after a restore failure succeeds"
retry_hash="$(t_hash_file "$REPLACE_FAIL_TARGET/AGENTS.md")"
t_eq "$fail_expected_hash" "$retry_hash" "repeated recovery restores the original bytes"
t_false "repeated recovery removes the verified backup" \
  test -f "$REPLACE_FAIL_TARGET/$fail_backup_rel"
t_false "repeated recovery clears the journal" \
  test -f "$REPLACE_FAIL_TARGET/.agentic/TRANSACTION"
second_retry="$("$CLI" --recover "$REPLACE_FAIL_TARGET" 2>&1)"
t_eq "0" "$?" "a third recovery is safe and idempotent"
if [[ "$second_retry" == *"no pending transaction"* ]]; then
  t_pass "idempotent recovery reports no pending transaction"
else
  t_fail "idempotent recovery reports no pending transaction (output: $second_retry)"
fi
second_hash="$(t_hash_file "$REPLACE_FAIL_TARGET/AGENTS.md")"
t_eq "$fail_expected_hash" "$second_hash" "idempotent recovery does not alter restored data"

# --- R5: manifest provenance is required before deletion. ---
MANIFEST_UNEXPECTED_TARGET="$TMP_BASE/manifest-unexpected"
mkdir -p "$MANIFEST_UNEXPECTED_TARGET"
unexpected_setup="$(bash "$TMP_BASE/kill-install.sh" "$ROOT" "$MANIFEST_UNEXPECTED_TARGET" write 5 2>&1)"
t_eq "137" "$?" "unexpected-manifest fixture was interrupted"
printf 'UNEXPECTED MANIFEST\n' > "$MANIFEST_UNEXPECTED_TARGET/.agentic/manifest.json"
unexpected_recover="$("$CLI" --recover "$MANIFEST_UNEXPECTED_TARGET" 2>&1)"
t_true "manifest without provenance is not silently deleted" test "$?" -ne 0
if [[ "$unexpected_recover" == *"no recorded provenance"* ]]; then
  t_pass "missing manifest provenance is reported"
else
  t_fail "missing manifest provenance is reported (output: $unexpected_recover)"
fi
if grep -qF 'UNEXPECTED MANIFEST' "$MANIFEST_UNEXPECTED_TARGET/.agentic/manifest.json" 2>/dev/null; then
  t_pass "unexpected manifest survives recovery"
else
  t_fail "unexpected manifest survives recovery"
fi
t_true "unverifiable manifest keeps its journal" \
  test -f "$MANIFEST_UNEXPECTED_TARGET/.agentic/TRANSACTION"

MANIFEST_MOD_TARGET="$TMP_BASE/manifest-modified"
mkdir -p "$MANIFEST_MOD_TARGET/.agentic/backups/provenance"
printf 'GENERATED MANIFEST\n' > "$TMP_BASE/generated-manifest"
generated_hash="$(t_hash_file "$TMP_BASE/generated-manifest")"
printf 'USER MODIFIED MANIFEST\n' > "$MANIFEST_MOD_TARGET/.agentic/manifest.json"
{
  journal_header manifest-modified .agentic/backups/provenance 1 0 1 0
  printf 'manifest_hash|%s\n' "$generated_hash"
} > "$MANIFEST_MOD_TARGET/.agentic/TRANSACTION"
mod_manifest_recover="$("$CLI" --recover "$MANIFEST_MOD_TARGET" 2>&1)"
t_true "user-modified manifest is not silently deleted" test "$?" -ne 0
if [[ "$mod_manifest_recover" == *"preserving user-modified or unexpected manifest"* ]]; then
  t_pass "manifest hash mismatch is reported"
else
  t_fail "manifest hash mismatch is reported (output: $mod_manifest_recover)"
fi
if grep -qF 'USER MODIFIED MANIFEST' "$MANIFEST_MOD_TARGET/.agentic/manifest.json" 2>/dev/null; then
  t_pass "user-modified manifest survives recovery"
else
  t_fail "user-modified manifest survives recovery"
fi
t_true "manifest hash mismatch keeps its journal" \
  test -f "$MANIFEST_MOD_TARGET/.agentic/TRANSACTION"

MANIFEST_MATCH_TARGET="$TMP_BASE/manifest-matching-provenance"
mkdir -p "$MANIFEST_MATCH_TARGET/.agentic/backups/provenance"
printf 'GENERATED MANIFEST\n' > "$MANIFEST_MATCH_TARGET/.agentic/manifest.json"
matching_hash="$(t_hash_file "$MANIFEST_MATCH_TARGET/.agentic/manifest.json")"
{
  journal_header manifest-match .agentic/backups/provenance 1 0 1 0
  printf 'manifest_hash|%s\n' "$matching_hash"
} > "$MANIFEST_MATCH_TARGET/.agentic/TRANSACTION"
matching_recover="$("$CLI" --recover "$MANIFEST_MATCH_TARGET" 2>&1)"
t_eq "0" "$?" "verified generated manifest is removable"
t_false "verified generated manifest is removed" \
  test -f "$MANIFEST_MATCH_TARGET/.agentic/manifest.json"
t_false "verified manifest recovery clears its journal" \
  test -f "$MANIFEST_MATCH_TARGET/.agentic/TRANSACTION"

# --- R6: a required backup that cannot be found is never accepted silently. ---
setup_missing_backup_target() {
  local target="$1"
  mkdir -p "$target/.agentic/backups/provenance" "$target/docs"
  printf 'OTHER BACKUP\n' > "$target/.agentic/backups/provenance/sentinel"
}

assert_incomplete_recovery() {
  local target="$1" output="$2" rc="$3" needle="$4" label="$5"
  t_true "$label returns a nonzero status" test "$rc" -ne 0
  if [[ "$output" == *"$needle"* ]]; then
    t_pass "$label names the missing or invalid backup"
  else
    t_fail "$label names the missing or invalid backup (output: $output)"
  fi
  if [[ "$output" == *"recovery incomplete"* ]]; then
    t_pass "$label reports incomplete recovery"
  else
    t_fail "$label reports incomplete recovery (output: $output)"
  fi
  if [[ "$output" != *"rollback complete"* ]]; then
    t_pass "$label does not claim a successful rollback"
  else
    t_fail "$label does not claim a successful rollback (output: $output)"
  fi
  t_true "$label preserves the transaction journal" \
    test -f "$target/.agentic/TRANSACTION"
  t_true "$label preserves remaining backups" \
    test -f "$target/.agentic/backups/provenance/sentinel"
}

MISSING_REPLACE_TARGET="$TMP_BASE/missing-replace-backup"
setup_missing_backup_target "$MISSING_REPLACE_TARGET"
printf 'INSTALLED REPLACE CONTENT\n' > "$MISSING_REPLACE_TARGET/AGENTS.md"
printf 'ORIGINAL REPLACE BYTES\n' > "$TMP_BASE/missing-replace-original"
missing_replace_installed_hash="$(t_hash_file "$MISSING_REPLACE_TARGET/AGENTS.md")"
missing_replace_original_hash="$(t_hash_file "$TMP_BASE/missing-replace-original")"
{
  journal_header missing-replace .agentic/backups/provenance 1 0 1 0
  printf 'PLAN|REPLACE|AGENTS.md|%s|.agentic/backups/provenance/AGENTS.md|%s\n' \
    "$missing_replace_installed_hash" "$missing_replace_original_hash"
} > "$MISSING_REPLACE_TARGET/.agentic/TRANSACTION"
missing_replace_out="$("$CLI" --recover "$MISSING_REPLACE_TARGET" 2>&1)"
missing_replace_rc=$?
assert_incomplete_recovery "$MISSING_REPLACE_TARGET" "$missing_replace_out" \
  "$missing_replace_rc" "missing required backup for AGENTS.md" "missing REPLACE backup"
t_eq "$missing_replace_installed_hash" \
  "$(t_hash_file "$MISSING_REPLACE_TARGET/AGENTS.md")" \
  "missing REPLACE backup leaves the destination unchanged"

missing_replace_retry="$("$CLI" --recover "$MISSING_REPLACE_TARGET" 2>&1)"
missing_replace_retry_rc=$?
assert_incomplete_recovery "$MISSING_REPLACE_TARGET" "$missing_replace_retry" \
  "$missing_replace_retry_rc" "missing required backup for AGENTS.md" \
  "repeated recovery with a missing REPLACE backup"
t_eq "$missing_replace_installed_hash" \
  "$(t_hash_file "$MISSING_REPLACE_TARGET/AGENTS.md")" \
  "repeated incomplete recovery leaves REPLACE data unchanged"

cp "$TMP_BASE/missing-replace-original" \
  "$MISSING_REPLACE_TARGET/.agentic/backups/provenance/AGENTS.md"
repaired_replace_out="$("$CLI" --recover "$MISSING_REPLACE_TARGET" 2>&1)"
t_eq "0" "$?" "recovery succeeds after the REPLACE backup is supplied"
t_eq "$missing_replace_original_hash" \
  "$(t_hash_file "$MISSING_REPLACE_TARGET/AGENTS.md")" \
  "repaired REPLACE recovery restores the recorded original bytes"
t_false "repaired REPLACE recovery consumes the verified backup" \
  test -f "$MISSING_REPLACE_TARGET/.agentic/backups/provenance/AGENTS.md"
t_false "repaired REPLACE recovery clears the journal" \
  test -f "$MISSING_REPLACE_TARGET/.agentic/TRANSACTION"
t_true "repaired REPLACE recovery keeps the pre-existing backup" \
  test -f "$MISSING_REPLACE_TARGET/.agentic/backups/provenance/sentinel"

MISSING_ORPHAN_REMOVE_TARGET="$TMP_BASE/missing-orphan-remove-backup"
setup_missing_backup_target "$MISSING_ORPHAN_REMOVE_TARGET"
printf 'ORIGINAL ORPHAN BYTES\n' > "$TMP_BASE/missing-orphan-remove-original"
missing_orphan_remove_hash="$(t_hash_file "$TMP_BASE/missing-orphan-remove-original")"
{
  journal_header missing-orphan-remove .agentic/backups/provenance 1 0 1 0
  printf 'PLAN|ORPHAN_REMOVE|docs/ORPHAN.md|%s|.agentic/backups/provenance/docs/ORPHAN.md|%s\n' \
    "$missing_orphan_remove_hash" "$missing_orphan_remove_hash"
} > "$MISSING_ORPHAN_REMOVE_TARGET/.agentic/TRANSACTION"
missing_orphan_remove_out="$("$CLI" --recover "$MISSING_ORPHAN_REMOVE_TARGET" 2>&1)"
missing_orphan_remove_rc=$?
assert_incomplete_recovery "$MISSING_ORPHAN_REMOVE_TARGET" \
  "$missing_orphan_remove_out" "$missing_orphan_remove_rc" \
  "missing required backup for docs/ORPHAN.md" "missing ORPHAN_REMOVE backup"
missing_orphan_remove_retry="$("$CLI" --recover "$MISSING_ORPHAN_REMOVE_TARGET" 2>&1)"
missing_orphan_remove_retry_rc=$?
assert_incomplete_recovery "$MISSING_ORPHAN_REMOVE_TARGET" \
  "$missing_orphan_remove_retry" "$missing_orphan_remove_retry_rc" \
  "missing required backup for docs/ORPHAN.md" \
  "repeated recovery with a missing ORPHAN_REMOVE backup"
t_false "repeated incomplete recovery does not fabricate the removed orphan" \
  test -e "$MISSING_ORPHAN_REMOVE_TARGET/docs/ORPHAN.md"

MISSING_ORPHAN_STRIP_TARGET="$TMP_BASE/missing-orphan-strip-backup"
setup_missing_backup_target "$MISSING_ORPHAN_STRIP_TARGET"
printf 'STRIPPED ORPHAN CONTENT\n' > "$MISSING_ORPHAN_STRIP_TARGET/CLAUDE.md"
printf 'ORIGINAL ORPHAN BLOCK\n' > "$TMP_BASE/missing-orphan-strip-original"
missing_orphan_strip_installed_hash="$(t_hash_file "$MISSING_ORPHAN_STRIP_TARGET/CLAUDE.md")"
missing_orphan_strip_original_hash="$(t_hash_file "$TMP_BASE/missing-orphan-strip-original")"
{
  journal_header missing-orphan-strip .agentic/backups/provenance 1 0 1 0
  printf 'PLAN|ORPHAN_STRIP|CLAUDE.md|%s|.agentic/backups/provenance/CLAUDE.md|%s\n' \
    "$missing_orphan_strip_installed_hash" "$missing_orphan_strip_original_hash"
} > "$MISSING_ORPHAN_STRIP_TARGET/.agentic/TRANSACTION"
missing_orphan_strip_out="$("$CLI" --recover "$MISSING_ORPHAN_STRIP_TARGET" 2>&1)"
missing_orphan_strip_rc=$?
assert_incomplete_recovery "$MISSING_ORPHAN_STRIP_TARGET" \
  "$missing_orphan_strip_out" "$missing_orphan_strip_rc" \
  "missing required backup for CLAUDE.md" "missing ORPHAN_STRIP backup"
t_eq "$missing_orphan_strip_installed_hash" \
  "$(t_hash_file "$MISSING_ORPHAN_STRIP_TARGET/CLAUDE.md")" \
  "missing ORPHAN_STRIP backup leaves the destination unchanged"
missing_orphan_strip_retry="$("$CLI" --recover "$MISSING_ORPHAN_STRIP_TARGET" 2>&1)"
missing_orphan_strip_retry_rc=$?
assert_incomplete_recovery "$MISSING_ORPHAN_STRIP_TARGET" \
  "$missing_orphan_strip_retry" "$missing_orphan_strip_retry_rc" \
  "missing required backup for CLAUDE.md" "repeated recovery with a missing ORPHAN_STRIP backup"
t_eq "$missing_orphan_strip_installed_hash" \
  "$(t_hash_file "$MISSING_ORPHAN_STRIP_TARGET/CLAUDE.md")" \
  "repeated incomplete recovery leaves ORPHAN_STRIP data unchanged"

MISSING_STATE_TARGET="$TMP_BASE/missing-state-backup"
setup_missing_backup_target "$MISSING_STATE_TARGET"
printf 'GENERATED SKILLS STATE\n' > "$MISSING_STATE_TARGET/.agentic/SKILLS.md"
printf 'ORIGINAL SKILLS STATE\n' > "$TMP_BASE/missing-state-original"
missing_state_generated_hash="$(t_hash_file "$MISSING_STATE_TARGET/.agentic/SKILLS.md")"
missing_state_original_hash="$(t_hash_file "$TMP_BASE/missing-state-original")"
{
  journal_header missing-state .agentic/backups/provenance 1 0 1 0
  printf 'STATE|SKILLS|.agentic/backups/provenance/SKILLS.md|0|%s|%s\n' \
    "$missing_state_generated_hash" "$missing_state_original_hash"
} > "$MISSING_STATE_TARGET/.agentic/TRANSACTION"
missing_state_out="$("$CLI" --recover "$MISSING_STATE_TARGET" 2>&1)"
missing_state_rc=$?
assert_incomplete_recovery "$MISSING_STATE_TARGET" "$missing_state_out" \
  "$missing_state_rc" "missing required backup for .agentic/SKILLS.md" "missing STATE backup"
t_eq "$missing_state_generated_hash" \
  "$(t_hash_file "$MISSING_STATE_TARGET/.agentic/SKILLS.md")" \
  "missing STATE backup leaves the state file unchanged"
missing_state_retry="$("$CLI" --recover "$MISSING_STATE_TARGET" 2>&1)"
missing_state_retry_rc=$?
assert_incomplete_recovery "$MISSING_STATE_TARGET" "$missing_state_retry" \
  "$missing_state_retry_rc" "missing required backup for .agentic/SKILLS.md" \
  "repeated recovery with a missing STATE backup"
t_eq "$missing_state_generated_hash" \
  "$(t_hash_file "$MISSING_STATE_TARGET/.agentic/SKILLS.md")" \
  "repeated incomplete recovery leaves STATE data unchanged"

DIGEST_MISMATCH_TARGET="$TMP_BASE/tampered-backup-digest"
setup_missing_backup_target "$DIGEST_MISMATCH_TARGET"
printf 'INSTALLED REPLACE CONTENT\n' > "$DIGEST_MISMATCH_TARGET/AGENTS.md"
printf 'TAMPERED BACKUP BYTES\n' > \
  "$DIGEST_MISMATCH_TARGET/.agentic/backups/provenance/AGENTS.md"
digest_mismatch_installed_hash="$(t_hash_file "$DIGEST_MISMATCH_TARGET/AGENTS.md")"
printf 'EXPECTED ORIGINAL BYTES\n' > "$TMP_BASE/digest-mismatch-expected"
digest_mismatch_expected_hash="$(t_hash_file "$TMP_BASE/digest-mismatch-expected")"
{
  journal_header digest-mismatch .agentic/backups/provenance 1 0 1 0
  printf 'PLAN|REPLACE|AGENTS.md|%s|.agentic/backups/provenance/AGENTS.md|%s\n' \
    "$digest_mismatch_installed_hash" "$digest_mismatch_expected_hash"
} > "$DIGEST_MISMATCH_TARGET/.agentic/TRANSACTION"
digest_mismatch_out="$("$CLI" --recover "$DIGEST_MISMATCH_TARGET" 2>&1)"
digest_mismatch_rc=$?
assert_incomplete_recovery "$DIGEST_MISMATCH_TARGET" "$digest_mismatch_out" \
  "$digest_mismatch_rc" "backup digest mismatch for AGENTS.md" "tampered backup digest"
t_true "tampered backup file is preserved" \
  test -f "$DIGEST_MISMATCH_TARGET/.agentic/backups/provenance/AGENTS.md"
t_eq "$digest_mismatch_installed_hash" \
  "$(t_hash_file "$DIGEST_MISMATCH_TARGET/AGENTS.md")" \
  "tampered backup digest leaves the destination unchanged"

# --- R7: recovery temporary files never overwrite or delete user files. ---
R7_TARGET="$TMP_BASE/safe-recovery-temp"
setup_replace_fixture "$R7_TARGET"
r7_backup_rel="$LAST_BACKUP_REL"
r7_expected_hash="$(t_hash_file "$R7_TARGET/$r7_backup_rel")"
r7_tmp_record="$TMP_BASE/r7-mktemp-path"
r7_old_record="$TMP_BASE/r7-old-temp-path"
printf 'PRE-EXISTING USER FILE\n' > "$TMP_BASE/r7-preexpected"
r7_out="$(bash "$TMP_BASE/restore-preexisting.sh" "$ROOT" "$R7_TARGET" \
  AGENTS.md "$r7_backup_rel" "$r7_expected_hash" "$r7_tmp_record" \
  "$r7_old_record" 2>&1)"
t_eq "0" "$?" "restoration succeeds with the predictable temp filename occupied"
r7_old_path="$(cat "$r7_old_record" 2>/dev/null)"
t_true "old predictable temp path was recorded" test -n "$r7_old_path"
t_eq "$(t_hash_file "$TMP_BASE/r7-preexpected")" "$(t_hash_file "$r7_old_path")" \
  "pre-existing user file matching the old temp name is unchanged"
t_eq "$r7_expected_hash" "$(t_hash_file "$R7_TARGET/AGENTS.md")" \
  "destination receives the correct original bytes"
t_true "original backup is still present after direct restoration" \
  test -f "$R7_TARGET/$r7_backup_rel"
r7_mktemp_path="$(cat "$r7_tmp_record" 2>/dev/null)"
t_true "generated mktemp path was recorded" test -n "$r7_mktemp_path"
t_false "generated mktemp temporary file is removed" test -e "$r7_mktemp_path"
r7_leaks="$(find "$R7_TARGET" -maxdepth 1 -type f -name '.agentic-recovery.*' \
  ! -path "$r7_old_path" -print 2>/dev/null)"
t_eq "" "$r7_leaks" "no recovery temporary files are leaked"
if [[ "$r7_out" == *"PRE-EXISTING USER FILE"* ]]; then
  t_fail "restoration output does not expose the pre-existing file (output: $r7_out)"
else
  t_pass "restoration output does not expose the pre-existing file"
fi

t_summary
