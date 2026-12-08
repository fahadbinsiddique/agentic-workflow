#!/usr/bin/env bash
# P3 rollback gate: apply failure is reversed, and removal conflicts are
# detected before any file is changed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
for lib in common validator profiles backup manifest render merge hooks integrations journal installer skills; do
  # shellcheck source=/dev/null
  source "lib/$lib.sh"
done

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-rollback.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

backup_dirs() {
  find "$1/.agentic/backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '
}

# --- Failure during apply reverses every write made by the partial install. ---
FAIL_TARGET="$TMP_BASE/apply-failure"
mkdir -p "$FAIL_TARGET"
HOOKS_ENABLED=0
t_true "plan initializes for rollback test" ai_plan_init
t_true "plan builds before the injected failure" \
  ai_plan_install "$ROOT" "$FAIL_TARGET" core 0.1.0-dev 2026-11-25 0 ""

# The second manifest entry is docs/TASKS.md. Removing its staged copy makes
# the second write fail after AGENTS.md and its parent directories were created.
rm -f "$AI_TEMP/desired.2"
apply_output="$(ai_apply_plan "$ROOT" "$FAIL_TARGET" core 0.1.0-dev 2026-11-25 \
  fixed-time "" 0 0 2>&1)"
apply_rc=$?
t_eq "1" "$apply_rc" "apply failure returns a general error"
if [[ "$apply_output" == *"rolling back"* ]]; then
  t_pass "apply failure announces rollback"
else
  t_fail "apply failure announces rollback"
fi
if [[ "$apply_output" == *"rollback complete"* ]]; then
  t_pass "rollback reports completion"
else
  t_fail "rollback reports completion"
fi
if [[ -e "$FAIL_TARGET/AGENTS.md" ]]; then t_fail "created file is removed on rollback"; else t_pass "created file is removed on rollback"; fi
if [[ -d "$FAIL_TARGET/docs" ]]; then t_fail "created directory is removed on rollback"; else t_pass "created directory is removed on rollback"; fi
if [[ -e "$FAIL_TARGET/.agentic/manifest.json" ]]; then t_fail "no manifest survives failed apply"; else t_pass "no manifest survives failed apply"; fi
ai_plan_cleanup

# --- A failure while chaining a hook cleans every partial artifact. ---
HOOK_FAIL_TARGET="$TMP_BASE/hook-apply-failure"
git init -q "$HOOK_FAIL_TARGET" >/dev/null 2>&1
HOOK_DIR="$HOOK_FAIL_TARGET/.git/hooks"
printf '#!/usr/bin/env bash\necho user\n' > "$HOOK_DIR/pre-commit"
chmod +x "$HOOK_DIR/pre-commit"
# Make the wrapper write fail after the user and framework copies are created.
mkdir -p "$HOOK_DIR/pre-commit.agentic-init-new"
HOOKS_ENABLED=1
t_true "hook rollback plan initializes" ai_plan_init
t_true "hook rollback plan builds" \
  ai_plan_install "$ROOT" "$HOOK_FAIL_TARGET" core 0.1.0-dev 2026-11-25 0 ""
hook_output="$(ai_apply_plan "$ROOT" "$HOOK_FAIL_TARGET" core 0.1.0-dev 2026-11-25 \
  fixed-time "" 0 0 2>&1)"
hook_rc=$?
t_eq "1" "$hook_rc" "hook install failure returns an error"
if [[ -e "$HOOK_DIR/pre-commit.agentic-init-user" || \
      -e "$HOOK_DIR/pre-commit.agentic-init-framework" ]]; then
  t_fail "partial hook copies are cleaned"
else
  t_pass "partial hook copies are cleaned"
fi
if [[ -e "$HOOK_FAIL_TARGET/AGENTS.md" ]]; then
  t_fail "hook failure rolls back created files"
else
  t_pass "hook failure rolls back created files"
fi
if [[ -e "$HOOK_FAIL_TARGET/.agentic/manifest.json" ]]; then
  t_fail "hook failure leaves no manifest"
else
  t_pass "hook failure leaves no manifest"
fi
t_eq "0" "$(backup_dirs "$HOOK_FAIL_TARGET")" \
  "hook failure removes its backup directory"
rmdir "$HOOK_DIR/pre-commit.agentic-init-new" 2>/dev/null || true
ai_plan_cleanup
HOOKS_ENABLED=0

# --- A failure after a REPLACE restores files and removes backup artifacts. ---
BACKUP_FAIL_TARGET="$TMP_BASE/backup-failure"
mkdir -p "$BACKUP_FAIL_TARGET"
t_status 0 "backup fixture install succeeds" "$CLI" "$BACKUP_FAIL_TARGET" --no-hooks >/dev/null
printf 'FIRST USER CHANGE\n' >> "$BACKUP_FAIL_TARGET/docs/TASKS.md"
printf 'SECOND USER CHANGE\n' >> "$BACKUP_FAIL_TARGET/docs/PROJECT_PROFILE.md"
t_true "backup rollback plan initializes" ai_plan_init
t_true "backup rollback plan builds" \
  ai_plan_install "$ROOT" "$BACKUP_FAIL_TARGET" core 0.1.0-dev 2026-11-25 1 ""
idx=0
seen_first=0
fail_index=""
for rec in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
  IFS='|' read -r action _ <<< "$rec"
  [[ "$action" == "INTEGRATION" ]] && continue
  idx=$((idx + 1))
  if [[ "$action" == "REPLACE" ]]; then
    if [[ "$seen_first" == "1" ]]; then fail_index="$idx"; break; fi
    seen_first=1
  fi
done
if [[ -n "$fail_index" ]]; then
  t_pass "two forced replacements are staged"
else
  t_fail "two forced replacements are staged"
fi
rm -f "$AI_TEMP/desired.$fail_index"
backup_output="$(ai_apply_plan "$ROOT" "$BACKUP_FAIL_TARGET" core 0.1.0-dev 2026-11-25 \
  fixed-time "" 1 0 2>&1)"
backup_rc=$?
t_eq "1" "$backup_rc" "failure after a replace returns an error"
if grep -qF 'FIRST USER CHANGE' "$BACKUP_FAIL_TARGET/docs/TASKS.md"; then
  t_pass "first replaced file is restored"
else
  t_fail "first replaced file is restored"
fi
if grep -qF 'SECOND USER CHANGE' "$BACKUP_FAIL_TARGET/docs/PROJECT_PROFILE.md"; then
  t_pass "second replaced file is restored"
else
  t_fail "second replaced file is restored"
fi
t_eq "0" "$(backup_dirs "$BACKUP_FAIL_TARGET")" \
  "failed apply removes its backup directory"
if [[ -f "$BACKUP_FAIL_TARGET/.agentic/manifest.json" ]]; then
  t_pass "existing manifest survives a failed apply"
else
  t_fail "existing manifest survives a failed apply"
fi
if [[ "$backup_output" == *"rollback complete"* ]]; then
  t_pass "backup failure reports rollback completion"
else
  t_fail "backup failure reports rollback completion"
fi
ai_plan_cleanup

# --- Removal conflict is detected before any write. ---
REMOVE_TARGET="$TMP_BASE/remove-conflict"
mkdir -p "$REMOVE_TARGET"
t_status 0 "fixture install succeeds" "$CLI" "$REMOVE_TARGET" --no-hooks >/dev/null
printf 'LOCAL CHANGE\n' >> "$REMOVE_TARGET/docs/TASKS.md"
BACKUPS_BEFORE="$(backup_dirs "$REMOVE_TARGET")"
remove_output="$($CLI --remove "$REMOVE_TARGET" 2>&1)"
remove_rc=$?
t_eq "5" "$remove_rc" "modified file blocks removal"
if [[ "$remove_output" == *"no files were removed"* ]]; then
  t_pass "removal conflict is explicit"
else
  t_fail "removal conflict is explicit"
fi
if [[ -f "$REMOVE_TARGET/docs/TASKS.md" ]] && grep -qF 'LOCAL CHANGE' "$REMOVE_TARGET/docs/TASKS.md"; then
  t_pass "conflicting file is untouched"
else
  t_fail "conflicting file is untouched"
fi
if [[ -f "$REMOVE_TARGET/.agentic/manifest.json" ]]; then
  t_pass "manifest survives a blocked removal"
else
  t_fail "manifest survives a blocked removal"
fi
t_eq "$BACKUPS_BEFORE" "$(backup_dirs "$REMOVE_TARGET")" "blocked removal creates no backup"

t_status 0 "forced removal succeeds" "$CLI" --remove --force "$REMOVE_TARGET" >/dev/null
if [[ -f "$REMOVE_TARGET/.agentic/manifest.json" ]]; then
  t_fail "forced removal deletes the manifest"
else
  t_pass "forced removal deletes the manifest"
fi
FORCED_BACKUP="$(find "$REMOVE_TARGET/.agentic/backups" -path '*-uninstall/docs/TASKS.md' -type f | head -n 1)"
if [[ -n "$FORCED_BACKUP" ]] && grep -qF 'LOCAL CHANGE' "$FORCED_BACKUP"; then
  t_pass "forced removal backs up the modified file"
else
  t_fail "forced removal backs up the modified file"
fi

t_summary
