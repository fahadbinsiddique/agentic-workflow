#!/usr/bin/env bash
# P7 removal gate: one plan for dry-run and real removal, hard conflicts that
# --force cannot bypass, state-file backups, and restoration after a late failure.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p7-remove.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

file_has() {
  t_file_has "$2" "$1" "$3"
}

backup_dirs() {
  find "$1/.agentic/backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '
}

# --- Both removal modes require an existing manifest. ---
MISSING="$TMP_BASE/missing"
mkdir -p "$MISSING"
t_status 4 "remove dry-run requires a manifest" "$CLI" --remove --dry-run "$MISSING"
t_status 4 "remove requires a manifest" "$CLI" --remove "$MISSING"

# --- Dry-run reports the real plan and writes nothing. ---
PLAIN="$TMP_BASE/plain"
mkdir -p "$PLAIN"
t_status 0 "fixture install with declaration" "$CLI" "$PLAIN" --no-hooks --with graphify
MANIFEST_BEFORE="$(cksum < "$PLAIN/.agentic/manifest.json")"
PLAN_OUTPUT="$("$CLI" --remove --dry-run "$PLAIN" 2>&1)"
PLAN_RC=$?
t_eq "0" "$PLAN_RC" "clean removal dry-run exits 0"
if [[ "$PLAN_OUTPUT" == *"REMOVE_FILE"* ]]; then
  t_pass "dry-run lists owned file removals"
else
  t_fail "dry-run lists owned file removals"
fi
if [[ "$PLAN_OUTPUT" == *"STRIP_FILE"* ]]; then
  t_pass "dry-run lists managed block strips"
else
  t_fail "dry-run lists managed block strips"
fi
t_eq "$MANIFEST_BEFORE" "$(cksum < "$PLAIN/.agentic/manifest.json")" \
  "dry-run does not rewrite the manifest"
t_true "dry-run leaves recorded files in place" test -f "$PLAIN/docs/TASKS.md"
t_eq "0" "$(backup_dirs "$PLAIN")" "dry-run creates no backups"

# --- A modified file conflicts in both modes and is never silently removed. ---
MOD="$TMP_BASE/modified"
mkdir -p "$MOD"
t_status 0 "modified fixture install" "$CLI" "$MOD" --no-hooks --with graphify
printf 'LOCAL REMOVE CHANGE\n' >> "$MOD/docs/TASKS.md"
t_status 5 "modified file blocks removal dry-run" "$CLI" --remove --dry-run "$MOD"
t_status 5 "modified file blocks removal" "$CLI" --remove "$MOD"
file_has "LOCAL REMOVE CHANGE" "$MOD/docs/TASKS.md" "conflicting edit is preserved"
t_eq "0" "$(backup_dirs "$MOD")" "blocked removal creates no backup"

t_status 0 "forced removal succeeds" "$CLI" --remove --force "$MOD"
REMOVE_BACKUP="$(find "$MOD/.agentic/backups" -mindepth 1 -maxdepth 1 -type d -name '*-uninstall' | head -n 1)"
if [[ -n "$REMOVE_BACKUP" ]]; then
  t_pass "uninstall backup directory exists"
else
  t_fail "uninstall backup directory exists"
fi
file_has "LOCAL REMOVE CHANGE" "$REMOVE_BACKUP/docs/TASKS.md" \
  "modified file is backed up before removal"
file_has '"schema": "1"' "$REMOVE_BACKUP/.agentic/manifest.json" \
  "installed manifest is backed up"
file_has "graphify" "$REMOVE_BACKUP/.agentic/INTEGRATIONS.md" \
  "integration note is backed up"
t_false "manifest is removed after successful removal" test -f "$MOD/.agentic/manifest.json"

# --- Uninstall backs up and removes the generated SKILLS.md note (AEF-009). ---
SKILLS_REMOVE="$TMP_BASE/skills-remove"
mkdir -p "$SKILLS_REMOVE"
t_status 0 "skills fixture install" "$CLI" "$SKILLS_REMOVE" --no-hooks \
  --skills backend-api,debugging
t_true "skills fixture writes SKILLS.md" test -f "$SKILLS_REMOVE/.agentic/SKILLS.md"
t_status 0 "removal with skills succeeds" "$CLI" --remove "$SKILLS_REMOVE"
SKILLS_BACKUP="$(find "$SKILLS_REMOVE/.agentic/backups" -mindepth 1 -maxdepth 1 \
  -type d -name '*-uninstall' | head -n 1)"
if [[ -n "$SKILLS_BACKUP" && -f "$SKILLS_BACKUP/.agentic/SKILLS.md" ]]; then
  t_pass "SKILLS.md is backed up before removal"
else
  t_fail "SKILLS.md is backed up before removal"
fi
file_has "backend-api" "$SKILLS_BACKUP/.agentic/SKILLS.md" \
  "SKILLS.md backup preserves skill state"
t_false "SKILLS.md is removed after successful removal" \
  test -f "$SKILLS_REMOVE/.agentic/SKILLS.md"
t_false "manifest is removed from the skills fixture" \
  test -f "$SKILLS_REMOVE/.agentic/manifest.json"

# --- Unsafe recorded paths are hard conflicts that --force cannot bypass. ---
UNSAFE="$TMP_BASE/unsafe"
mkdir -p "$UNSAFE"
t_status 0 "unsafe fixture install" "$CLI" "$UNSAFE" --no-hooks
printf 'DO NOT REMOVE\n' > "$TMP_BASE/outside-owned"
t_replace_text "$UNSAFE/.agentic/manifest.json" \
  '"file":"docs/TASKS.md' '"file":"../outside-owned'
t_status 5 "unsafe record blocks removal dry-run" "$CLI" --remove --dry-run "$UNSAFE"
t_status 5 "force cannot bypass an unsafe record" "$CLI" --remove --force "$UNSAFE"
file_has "DO NOT REMOVE" "$TMP_BASE/outside-owned" "outside file is untouched"
file_has '"schema": "1"' "$UNSAFE/.agentic/manifest.json" \
  "manifest survives a hard conflict"

# --- Symlinked recorded paths are hard conflicts that --force cannot bypass. ---
SYMLINK="$TMP_BASE/symlinked"
mkdir -p "$SYMLINK"
t_status 0 "symlink fixture install" "$CLI" "$SYMLINK" --no-hooks
printf 'outside task\n' > "$TMP_BASE/outside-task.md"
rm -f "$SYMLINK/docs/TASKS.md"
ln -s "$TMP_BASE/outside-task.md" "$SYMLINK/docs/TASKS.md"
t_status 5 "symlinked record blocks removal dry-run" "$CLI" --remove --dry-run "$SYMLINK"
t_status 5 "force cannot bypass a symlinked record" "$CLI" --remove --force "$SYMLINK"
t_true "symlinked record survives" test -L "$SYMLINK/docs/TASKS.md"
file_has "outside task" "$TMP_BASE/outside-task.md" "symlink target is untouched"

# --- Invalid installed manifests fail validation before any plan is read. ---
INVALID="$TMP_BASE/invalid"
mkdir -p "$INVALID"
t_status 0 "invalid fixture install" "$CLI" "$INVALID" --no-hooks
printf '{\n  "schema": "2"\n}\n' > "$INVALID/.agentic/manifest.json"
t_status 6 "remove rejects an invalid manifest" "$CLI" --remove "$INVALID"
t_status 6 "remove dry-run rejects an invalid manifest" "$CLI" --remove --dry-run "$INVALID"
t_status 6 "update rejects an invalid manifest" "$CLI" --update "$INVALID"

# --- A symlinked parent in a recorded path is a hard conflict. ---
PARENT_SYM="$TMP_BASE/parent-symlink"
mkdir -p "$PARENT_SYM"
t_status 0 "parent symlink fixture install" "$CLI" "$PARENT_SYM" --no-hooks
mv "$PARENT_SYM/docs" "$TMP_BASE/real-docs"
ln -s "$TMP_BASE/real-docs" "$PARENT_SYM/docs"
t_status 5 "symlinked parent blocks removal dry-run" "$CLI" --remove --dry-run "$PARENT_SYM"
t_status 5 "force cannot bypass a symlinked parent" "$CLI" --remove --force "$PARENT_SYM"
t_true "symlinked parent survives" test -L "$PARENT_SYM/docs"
t_true "real docs survive" test -f "$TMP_BASE/real-docs/TASKS.md"

# --- A recorded path occupied by a directory is a hard conflict. ---
DIR_RECORD="$TMP_BASE/dir-record"
mkdir -p "$DIR_RECORD"
t_status 0 "directory fixture install" "$CLI" "$DIR_RECORD" --no-hooks
rm -f "$DIR_RECORD/docs/TASKS.md"
mkdir -p "$DIR_RECORD/docs/TASKS.md"
t_status 5 "directory record blocks removal dry-run" "$CLI" --remove --dry-run "$DIR_RECORD"
t_status 5 "force cannot bypass a directory record" "$CLI" --remove --force "$DIR_RECORD"
t_true "directory record survives" test -d "$DIR_RECORD/docs/TASKS.md"

# --- A late state-file deletion failure is rolled back. ---
ROLLBACK="$TMP_BASE/rollback"
mkdir -p "$ROLLBACK"
t_status 0 "rollback fixture install" "$CLI" "$ROLLBACK" --no-hooks --with graphify \
  --skills backend-api
for lib in common validator profiles backup manifest render merge hooks integrations detector journal installer; do
  # shellcheck source=/dev/null
  source "lib/$lib.sh"
done

# Inject a failure on the final state-file deletion only. The files really are
# deleted first, so restoration must come from the removal backup directory.
rm() {
  local arg fail=0
  for arg in "$@"; do
    case "$arg" in
      *"/.agentic/manifest.json"|*"/.agentic/INTEGRATIONS.md"|*"/.agentic/SKILLS.md") fail=1 ;;
    esac
  done
  command rm "$@" || return $?
  (( fail == 1 )) && return 1
  return 0
}

ai_plan_init
t_status 1 "injected state deletion failure returns an error" ai_uninstall "$ROLLBACK" 0
t_true "manifest is restored after a late failure" test -f "$ROLLBACK/.agentic/manifest.json"
t_true "integration note is restored after a late failure" test -f "$ROLLBACK/.agentic/INTEGRATIONS.md"
t_true "skills note is restored after a late failure" test -f "$ROLLBACK/.agentic/SKILLS.md"
t_true "owned file is restored after a late failure" test -f "$ROLLBACK/docs/TASKS.md"
file_has "agentic-init:begin" "$ROLLBACK/AGENTS.md" "managed block is restored"
ai_plan_cleanup

# --- A malformed managed block fails planning without leaking the temp dir. ---
BAD_BLOCK="$TMP_BASE/bad-block"
mkdir -p "$BAD_BLOCK"
t_status 0 "malformed fixture install" "$CLI" "$BAD_BLOCK" --no-hooks
printf '%s\n' '<!-- agentic-init:begin -->' >> "$BAD_BLOCK/AGENTS.md"
NEW_HASH="$(t_hash_file "$BAD_BLOCK/AGENTS.md")"
OLD_HASH="$(sed -n 's/.*{"file":"AGENTS.md|\([^|]*\)|.*/\1/p' \
  "$BAD_BLOCK/.agentic/manifest.json" | head -n 1)"
t_replace_text "$BAD_BLOCK/.agentic/manifest.json" \
  "\"file\":\"AGENTS.md|$OLD_HASH|" "\"file\":\"AGENTS.md|$NEW_HASH|"
ai_plan_init
PLAN_TEMP="$AI_TEMP"
t_status 6 "malformed block fails planning" ai_uninstall "$BAD_BLOCK" 0
t_false "planning temp directory is cleaned up" test -d "$PLAN_TEMP"
ai_plan_cleanup

t_summary
