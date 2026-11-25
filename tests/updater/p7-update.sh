#!/usr/bin/env bash
# P7 update gate: profile changes reconcile recorded orphans, hard conflicts
# survive --force, and dry-run reports orphan actions without writing.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p7-update.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

file_has() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF "$needle" "$file"; then
    t_pass "$label"
  else
    t_fail "$label"
  fi
}

file_lacks() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF "$needle" "$file"; then
    t_fail "$label"
  else
    t_pass "$label"
  fi
}

backup_dirs() {
  find "$1/.agentic/backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '
}

manifest_records() {
  grep -F "\"file\":\"$2|\"" "$1" 2>/dev/null | head -n 1
}

# --- Dry-run shows orphan actions and writes nothing. ---
FULL="$TMP_BASE/full"
mkdir -p "$FULL"
printf '# My local Claude notes\n\nKeep this line.\n' > "$FULL/CLAUDE.md"
t_status 0 "fixture full install" "$CLI" "$FULL" --full --no-hooks
t_true "full-only owned file is installed" test -f "$FULL/.agent/templates/plan.md"
t_true "full-only managed file is installed" test -f "$FULL/CLAUDE.md"
MANIFEST_BEFORE="$(cksum < "$FULL/.agentic/manifest.json")"
DRY_OUTPUT="$("$CLI" --update --profile minimal --dry-run "$FULL" 2>&1)"
DRY_RC=$?
t_eq "0" "$DRY_RC" "orphan dry-run exits 0"
if [[ "$DRY_OUTPUT" == *"ORPHAN_REMOVE"* ]]; then
  t_pass "dry-run lists owned orphan removals"
else
  t_fail "dry-run lists owned orphan removals"
fi
if [[ "$DRY_OUTPUT" == *"ORPHAN_STRIP"* ]]; then
  t_pass "dry-run lists managed orphan strips"
else
  t_fail "dry-run lists managed orphan strips"
fi
t_eq "$MANIFEST_BEFORE" "$(cksum < "$FULL/.agentic/manifest.json")" \
  "dry-run does not rewrite the manifest"
t_true "dry-run leaves the owned orphan in place" test -f "$FULL/.agent/templates/plan.md"

# --- Reconciliation removes owned orphans and strips managed orphans. ---
t_status 0 "profile change update succeeds" "$CLI" --update --profile minimal "$FULL"
t_false "owned orphan is removed" test -e "$FULL/.agent/templates/plan.md"
t_true "managed orphan survives as user-owned content" test -f "$FULL/CLAUDE.md"
file_lacks "agentic-init:begin" "$FULL/CLAUDE.md" "managed block is stripped from the orphan"
file_has "Keep this line." "$FULL/CLAUDE.md" "user content survives the orphan strip"
if [[ -n "$(manifest_records "$FULL/.agentic/manifest.json" "CLAUDE.md")" ]]; then
  t_fail "managed orphan is no longer recorded"
else
  t_pass "managed orphan is no longer recorded"
fi
if [[ -n "$(manifest_records "$FULL/.agentic/manifest.json" ".agent/templates/plan.md")" ]]; then
  t_fail "owned orphan is no longer recorded"
else
  t_pass "owned orphan is no longer recorded"
fi
ORPHAN_BACKUP="$(find "$FULL/.agentic/backups" -path '*/.agent/templates/plan.md' -type f | head -n 1)"
if [[ -n "$ORPHAN_BACKUP" ]]; then
  t_pass "orphan removal is backed up"
else
  t_fail "orphan removal is backed up"
fi

# --- A modified orphan blocks the update; --force backs it up first. ---
MOD="$TMP_BASE/modified-orphan"
mkdir -p "$MOD"
t_status 0 "modified fixture install" "$CLI" "$MOD" --full --no-hooks
printf 'KEEP ORPHAN\n' >> "$MOD/.agent/templates/plan.md"
t_status 5 "modified orphan blocks the update" "$CLI" --update --profile minimal "$MOD"
file_has "KEEP ORPHAN" "$MOD/.agent/templates/plan.md" "modified orphan is untouched"
t_eq "0" "$(backup_dirs "$MOD")" "blocked update creates no backup"
t_status 0 "force reconciles the modified orphan" "$CLI" --update --profile minimal --force "$MOD"
t_false "modified orphan is removed after force" test -e "$MOD/.agent/templates/plan.md"
FORCED_BACKUP="$(find "$MOD/.agentic/backups" -path '*/.agent/templates/plan.md' -type f | head -n 1)"
file_has "KEEP ORPHAN" "$FORCED_BACKUP" "modified orphan is backed up before removal"

# --- Symlinked and unsafe orphans are hard conflicts even with --force. ---
SYMLINK="$TMP_BASE/symlink-orphan"
mkdir -p "$SYMLINK"
t_status 0 "symlink fixture install" "$CLI" "$SYMLINK" --full --no-hooks
printf 'outside plan\n' > "$TMP_BASE/outside-plan.md"
rm -f "$SYMLINK/.agent/templates/plan.md"
ln -s "$TMP_BASE/outside-plan.md" "$SYMLINK/.agent/templates/plan.md"
t_status 5 "symlinked orphan blocks dry-run" "$CLI" --update --profile minimal --dry-run "$SYMLINK"
t_status 5 "force cannot bypass a symlinked orphan" "$CLI" --update --profile minimal --force "$SYMLINK"
t_true "symlinked orphan survives" test -L "$SYMLINK/.agent/templates/plan.md"
file_has "outside plan" "$TMP_BASE/outside-plan.md" "symlink target is untouched"

UNSAFE="$TMP_BASE/unsafe-orphan"
mkdir -p "$UNSAFE"
t_status 0 "unsafe fixture install" "$CLI" "$UNSAFE" --full --no-hooks
printf 'DO NOT TOUCH\n' > "$TMP_BASE/outside-owned-update"
t_replace_text "$UNSAFE/.agentic/manifest.json" \
  '"file":"CLAUDE.md' '"file":"../outside-owned-update'
t_status 5 "force cannot bypass an unsafe orphan record" \
  "$CLI" --update --profile minimal --force "$UNSAFE"
file_has "DO NOT TOUCH" "$TMP_BASE/outside-owned-update" "outside file is untouched"

# --- A managed orphan edited after install is stripped without a hash gate. ---
MANAGED_MOD="$TMP_BASE/managed-modified"
mkdir -p "$MANAGED_MOD"
printf '# Local header\n\n' > "$MANAGED_MOD/CLAUDE.md"
t_status 0 "managed fixture install" "$CLI" "$MANAGED_MOD" --full --no-hooks
printf 'MY LOCAL NOTE\n' >> "$MANAGED_MOD/CLAUDE.md"
t_status 0 "modified managed orphan does not block update" \
  "$CLI" --update --profile minimal "$MANAGED_MOD"
file_has "MY LOCAL NOTE" "$MANAGED_MOD/CLAUDE.md" "post-install managed edit survives"
file_lacks "agentic-init:begin" "$MANAGED_MOD/CLAUDE.md" "managed block is stripped"
# Multiple backup directories exist (install + update), so check every
# candidate rather than relying on filesystem enumeration order.
if grep -qF "MY LOCAL NOTE" "$MANAGED_MOD"/.agentic/backups/*/CLAUDE.md 2>/dev/null; then
  t_pass "managed orphan is backed up before strip"
else
  t_fail "managed orphan is backed up before strip"
fi

# --- A symlinked parent in a recorded path is a hard conflict. ---
PARENT_SYM="$TMP_BASE/parent-symlink-orphan"
mkdir -p "$PARENT_SYM"
t_status 0 "parent symlink fixture install" "$CLI" "$PARENT_SYM" --full --no-hooks
mv "$PARENT_SYM/.agent/templates" "$TMP_BASE/real-templates"
ln -s "$TMP_BASE/real-templates" "$PARENT_SYM/.agent/templates"
t_status 5 "symlinked parent blocks dry-run" \
  "$CLI" --update --profile minimal --dry-run "$PARENT_SYM"
t_status 5 "force cannot bypass a symlinked parent" \
  "$CLI" --update --profile minimal --force "$PARENT_SYM"
t_true "symlinked parent survives" test -L "$PARENT_SYM/.agent/templates"
t_true "real template directory survives" test -f "$TMP_BASE/real-templates/plan.md"

# --- A recorded path occupied by a directory is a hard conflict. ---
DIR_ORPHAN="$TMP_BASE/dir-orphan"
mkdir -p "$DIR_ORPHAN"
t_status 0 "directory fixture install" "$CLI" "$DIR_ORPHAN" --full --no-hooks
rm -f "$DIR_ORPHAN/.agent/templates/plan.md"
mkdir -p "$DIR_ORPHAN/.agent/templates/plan.md"
t_status 5 "directory orphan blocks dry-run" \
  "$CLI" --update --profile minimal --dry-run "$DIR_ORPHAN"
t_status 5 "force cannot bypass a directory orphan" \
  "$CLI" --update --profile minimal --force "$DIR_ORPHAN"
t_true "directory record survives" test -d "$DIR_ORPHAN/.agent/templates/plan.md"

# --- Same-profile updates produce no orphan actions. ---
SAME="$TMP_BASE/same-profile"
mkdir -p "$SAME"
t_status 0 "same-profile fixture install" "$CLI" "$SAME" --no-hooks
t_output_has "orphan-remove=0 orphan-strip=0" \
  "same-profile update reports no orphan actions" "$CLI" --update --dry-run "$SAME"

t_summary
