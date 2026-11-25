#!/usr/bin/env bash
# P3 behavioral gate: manifest install, conflicts, idempotency, integrations,
# backup preservation, and removal. Uses only the public CLI.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p3.XXXXXX")" || exit 1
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

# --- Fresh install preserves user-owned content outside the managed block. ---
TARGET="$TMP_BASE/project"
mkdir -p "$TARGET/docs"
printf '# My Project Rules\n\nKeep this sentence.\n' > "$TARGET/AGENTS.md"
t_status 0 "fresh install succeeds" "$CLI" "$TARGET" --no-hooks
t_true "install writes the manifest" test -f "$TARGET/.agentic/manifest.json"
t_output_has "installed (framework 0.1.0, profile core)" "status reads the manifest" "$CLI" --status "$TARGET"
file_has "Keep this sentence." "$TARGET/AGENTS.md" "user content survives install"
file_has "agentic-init:begin" "$TARGET/AGENTS.md" "managed block is installed"
file_has "agentic-init:end" "$TARGET/AGENTS.md" "managed block is closed"
if grep -q '{{' "$TARGET/docs/PROJECT_PROFILE.md"; then
  t_fail "template placeholders are rendered"
else
  t_pass "template placeholders are rendered"
fi
BACKUPS_AFTER_INSTALL="$(backup_dirs "$TARGET")"

# --- Re-run is a true no-op: no manifest rewrite and no new backup. ---
BEFORE_STAT="$(t_stat_signature "$TARGET/.agentic/manifest.json")"
sleep 1
t_status 0 "repeated install succeeds" "$CLI" "$TARGET" --no-hooks
AFTER_STAT="$(t_stat_signature "$TARGET/.agentic/manifest.json")"
t_eq "$BEFORE_STAT" "$AFTER_STAT" "idempotent re-run does not rewrite the manifest"
t_eq "$BACKUPS_AFTER_INSTALL" "$(backup_dirs "$TARGET")" "idempotent re-run creates no backup"
t_output_has "Summary: create=0 replace=0" "plan reports no changes on re-run" "$CLI" "$TARGET" --dry-run --no-hooks

# --- Conflicts stop before writing; --force backs up before replacing. ---
printf 'USER CHANGE IN TASKS\n' >> "$TARGET/docs/TASKS.md"
t_status 5 "modified owned file is a conflict" "$CLI" "$TARGET" --no-hooks
file_has "USER CHANGE IN TASKS" "$TARGET/docs/TASKS.md" "conflicting user edit is preserved"
t_eq "$BACKUPS_AFTER_INSTALL" "$(backup_dirs "$TARGET")" "conflict creates no backup"
t_output_has "unresolved conflicts" "conflict is reported explicitly" "$CLI" "$TARGET" --no-hooks

t_status 0 "--force backs up and replaces" "$CLI" "$TARGET" --no-hooks --force
file_lacks "USER CHANGE IN TASKS" "$TARGET/docs/TASKS.md" "forced install replaces the owned file"
BACKUP_FILE="$(find "$TARGET/.agentic/backups" -path '*/docs/TASKS.md' -type f | head -n 1)"
file_has "USER CHANGE IN TASKS" "$BACKUP_FILE" "forced replacement is recoverable from backup"
file_has "# Tasks and Execution Backlog" "$TARGET/docs/TASKS.md" \
  "forced replacement uses its own staged template"
file_lacks "Canonical project instructions" "$TARGET/docs/TASKS.md" \
  "forced replacement is not another entry's staged file"

printf 'DRY RUN ONLY\n' >> "$TARGET/docs/PROJECT_PROFILE.md"
t_status 5 "dry-run reports conflicts without writing" "$CLI" "$TARGET" --dry-run --no-hooks
file_has "DRY RUN ONLY" "$TARGET/docs/PROJECT_PROFILE.md" "dry-run leaves the conflicting file untouched"
t_status 0 "--force clears the dry-run conflict" "$CLI" "$TARGET" --no-hooks --force

# --- Unsafe destinations are conflicts, not silent overwrites. ---
SYM_TARGET="$TMP_BASE/symlink-project"
mkdir -p "$SYM_TARGET/docs"
printf 'outside\n' > "$TMP_BASE/outside.md"
ln -s "$TMP_BASE/outside.md" "$SYM_TARGET/docs/TASKS.md"
t_status 5 "symlink destination is a conflict" "$CLI" "$SYM_TARGET" --no-hooks
if [[ -e "$SYM_TARGET/AGENTS.md" ]]; then
  t_fail "no files are written when a symlink conflicts"
else
  t_pass "no files are written when a symlink conflicts"
fi
if [[ -L "$SYM_TARGET/docs/TASKS.md" ]]; then
  t_pass "conflicting symlink is left intact"
else
  t_fail "conflicting symlink is left intact"
fi

DIR_TARGET="$TMP_BASE/directory-project"
mkdir -p "$DIR_TARGET/docs/TASKS.md"
t_status 5 "directory destination is a conflict" "$CLI" "$DIR_TARGET" --no-hooks

# --- Optional integrations are declarations only and are sticky by default. ---
INT_TARGET="$TMP_BASE/integration-project"
mkdir -p "$INT_TARGET"
t_status 0 "--with writes a declaration" "$CLI" "$INT_TARGET" --no-hooks --with graphify
t_output_has "integrations=1" "manifest records the opt-in" "$CLI" --status "$INT_TARGET"
file_has "uv tool install graphifyy" "$INT_TARGET/.agentic/INTEGRATIONS.md" "advisory command is recorded"
file_has "never grants permission" "$INT_TARGET/.agentic/INTEGRATIONS.md" "advisory warns against auto-install"
if [[ -d "$INT_TARGET/graphify-out" ]]; then t_fail "no tool artifacts are created"; else t_pass "no tool artifacts are created"; fi
if [[ -e "$INT_TARGET/.git/hooks/post-commit" ]]; then t_fail "no external hooks are installed"; else t_pass "no external hooks are installed"; fi

t_status 0 "update carries the declaration forward" "$CLI" "$INT_TARGET" --no-hooks
t_output_has "integrations=1" "declaration survives an update without --with" "$CLI" --status "$INT_TARGET"
t_status 0 "--clear-integrations removes the declaration" "$CLI" "$INT_TARGET" --no-hooks --clear-integrations
t_output_has "integrations=0" "manifest no longer records the opt-in" "$CLI" --status "$INT_TARGET"
if [[ -e "$INT_TARGET/.agentic/INTEGRATIONS.md" ]]; then
  t_fail "advisory document is removed on clear"
else
  t_pass "advisory document is removed on clear"
fi
t_status 2 "--with and --clear-integrations conflict" "$CLI" --with graphify --clear-integrations "$INT_TARGET"

# --- Removal strips only managed blocks and backs up every recorded file. ---
t_status 0 "remove with force completes" "$CLI" --remove --force "$TARGET"
if [[ -f "$TARGET/.agentic/manifest.json" ]]; then t_fail "manifest is removed"; else t_pass "manifest is removed"; fi
if [[ -f "$TARGET/docs/TASKS.md" ]]; then t_fail "owned file is removed"; else t_pass "owned file is removed"; fi
file_has "Keep this sentence." "$TARGET/AGENTS.md" "user content survives removal"
file_lacks "agentic-init:begin" "$TARGET/AGENTS.md" "managed block is stripped on removal"
REMOVE_BACKUP="$(find "$TARGET/.agentic/backups" -path '*-uninstall/docs/TASKS.md' -type f | head -n 1)"
if [[ -n "$REMOVE_BACKUP" ]]; then t_pass "removal writes a backup"; else t_fail "removal writes a backup"; fi

t_status 4 "--update requires an existing installation" "$CLI" --update "$TMP_BASE/absent"
t_status 4 "--remove requires an existing installation" "$CLI" --remove "$TMP_BASE/absent"

t_summary
