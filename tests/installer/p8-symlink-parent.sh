#!/usr/bin/env bash
# P8 symlink-parent gate (AEF-008): planning must reject destination paths
# whose parent chain traverses a symlink, with the same hard conflict and exit
# code as a real install/update, and without any mutation.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-symlink-parent.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

snapshot() {
  t_snapshot_tree "$1"
}

backup_dirs() {
  find "$1/.agentic/backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '
}

# Pair each CONFLICT_HARD record with its reason so dry-run and real output can
# be compared without depending on unrelated header or summary lines.
conflict_verdict() {
  awk '/CONFLICT_HARD/ {
    sub(/^[[:space:]]+/, "")
    verdict = $0
    getline
    sub(/^[[:space:]]+/, "")
    print verdict " | " $0
  }' "$1"
}

# --- A fresh install with a symlinked docs parent conflicts in plan and apply. ---
FRESH="$TMP_BASE/fresh"
FRESH_OUT="$TMP_BASE/fresh-outside"
mkdir -p "$FRESH" "$FRESH_OUT"
ln -s "$FRESH_OUT" "$FRESH/docs"
FRESH_BEFORE="$(snapshot "$FRESH")"
FRESH_OUT_BEFORE="$(snapshot "$FRESH_OUT")"

FRESH_DRY="$TMP_BASE/fresh-dry.out"
"$CLI" "$FRESH" --profile minimal --dry-run --no-hooks >"$FRESH_DRY" 2>&1
FRESH_DRY_RC=$?
t_eq "5" "$FRESH_DRY_RC" "dry-run exits 5 for a symlinked parent"
t_file_has "$FRESH_DRY" "CONFLICT_HARD" "dry-run records a hard conflict"
t_file_has "$FRESH_DRY" "docs/TASKS.md" "dry-run names the affected destination"
t_file_has "$FRESH_DRY" "docs/PROJECT_PROFILE.md" "dry-run names every affected destination"
t_file_has "$FRESH_DRY" "reason: symlink in destination path" \
  "dry-run reports the symlinked-parent reason"
t_eq "$FRESH_BEFORE" "$(snapshot "$FRESH")" "dry-run leaves the target unchanged"
t_eq "$FRESH_OUT_BEFORE" "$(snapshot "$FRESH_OUT")" \
  "dry-run leaves the symlink target unchanged"
t_false "dry-run creates no state directory" test -e "$FRESH/.agentic"
t_eq "0" "$(backup_dirs "$FRESH")" "dry-run creates no backup"

FRESH_REAL="$TMP_BASE/fresh-real.out"
"$CLI" "$FRESH" --profile minimal --no-hooks >"$FRESH_REAL" 2>&1
FRESH_REAL_RC=$?
t_eq "5" "$FRESH_REAL_RC" "real install exits 5 for a symlinked parent"
t_file_has "$FRESH_REAL" "installation aborted: unresolved conflicts" \
  "real install aborts before applying"
t_file_has "$FRESH_REAL" "reason: symlink in destination path" \
  "real install reports the same reason"
t_eq "$(conflict_verdict "$FRESH_DRY")" "$(conflict_verdict "$FRESH_REAL")" \
  "dry-run and real install report identical hard conflicts"
t_eq "$FRESH_BEFORE" "$(snapshot "$FRESH")" "real install leaves the target unchanged"
t_eq "$FRESH_OUT_BEFORE" "$(snapshot "$FRESH_OUT")" \
  "real install leaves the symlink target unchanged"
t_false "real install creates no state directory" test -e "$FRESH/.agentic"
t_eq "0" "$(backup_dirs "$FRESH")" "real install creates no backup"

FRESH_FORCE_DRY="$TMP_BASE/fresh-force-dry.out"
"$CLI" "$FRESH" --profile minimal --dry-run --force --no-hooks >"$FRESH_FORCE_DRY" 2>&1
t_eq "5" "$?" "--force dry-run cannot bypass a symlinked parent"
t_file_has "$FRESH_FORCE_DRY" "CONFLICT_HARD" \
  "--force dry-run still records the hard conflict"

FRESH_FORCE="$TMP_BASE/fresh-force.out"
"$CLI" "$FRESH" --profile minimal --force --no-hooks >"$FRESH_FORCE" 2>&1
t_eq "5" "$?" "--force install cannot bypass a symlinked parent"
t_eq "$FRESH_BEFORE" "$(snapshot "$FRESH")" \
  "forced install leaves the target unchanged"
t_eq "$FRESH_OUT_BEFORE" "$(snapshot "$FRESH_OUT")" \
  "forced install leaves the symlink target unchanged"
t_true "the symlinked parent remains a symlink" test -L "$FRESH/docs"

# --- C1: a higher-level ancestor symlink is rejected at plan time. ---
DEEP="$TMP_BASE/deep"
DEEP_OUT="$TMP_BASE/deep-outside"
mkdir -p "$DEEP" "$DEEP_OUT"
ln -s "$DEEP_OUT" "$DEEP/.agents"
DEEP_BEFORE="$(snapshot "$DEEP")"
DEEP_OUT_BEFORE="$(snapshot "$DEEP_OUT")"

DEEP_DRY="$TMP_BASE/deep-dry.out"
"$CLI" "$DEEP" --profile core --dry-run --no-hooks >"$DEEP_DRY" 2>&1
t_eq "5" "$?" "C1 dry-run exits 5 for a higher-level symlinked ancestor"
t_file_has "$DEEP_DRY" "CONFLICT_HARD" "C1 dry-run records a hard conflict"
t_file_has "$DEEP_DRY" ".agents/skills/README.md" "C1 dry-run names a deep destination"
t_file_has "$DEEP_DRY" "reason: symlink in destination path" \
  "C1 dry-run reports the symlinked-ancestor reason"
t_eq "$DEEP_BEFORE" "$(snapshot "$DEEP")" "C1 dry-run leaves the target unchanged"
t_eq "$DEEP_OUT_BEFORE" "$(snapshot "$DEEP_OUT")" \
  "C1 dry-run leaves the outside directory unchanged"
t_false "C1 dry-run creates no state directory" test -e "$DEEP/.agentic"

DEEP_REAL="$TMP_BASE/deep-real.out"
"$CLI" "$DEEP" --profile core --no-hooks >"$DEEP_REAL" 2>&1
t_eq "5" "$?" "C1 real install exits 5 for a higher-level symlinked ancestor"
t_file_has "$DEEP_REAL" "installation aborted: unresolved conflicts" \
  "C1 real install aborts before applying"
t_file_has "$DEEP_REAL" "reason: symlink in destination path" \
  "C1 real install reports the same reason"
t_eq "$(conflict_verdict "$DEEP_DRY")" "$(conflict_verdict "$DEEP_REAL")" \
  "C1 dry-run and real install report identical hard conflicts"
t_eq "$DEEP_BEFORE" "$(snapshot "$DEEP")" "C1 real install leaves the target unchanged"
t_eq "$DEEP_OUT_BEFORE" "$(snapshot "$DEEP_OUT")" \
  "C1 real install leaves the outside directory unchanged"
t_false "C1 real install creates no state directory" test -e "$DEEP/.agentic"

DEEP_FORCE_DRY="$TMP_BASE/deep-force-dry.out"
"$CLI" "$DEEP" --profile core --dry-run --force --no-hooks >"$DEEP_FORCE_DRY" 2>&1
t_eq "5" "$?" "C1 --force dry-run cannot bypass a higher-level symlinked ancestor"
t_file_has "$DEEP_FORCE_DRY" "CONFLICT_HARD" \
  "C1 --force dry-run still records the hard conflict"

DEEP_FORCE="$TMP_BASE/deep-force.out"
"$CLI" "$DEEP" --profile core --force --no-hooks >"$DEEP_FORCE" 2>&1
t_eq "5" "$?" "C1 --force install cannot bypass a higher-level symlinked ancestor"
t_eq "$DEEP_BEFORE" "$(snapshot "$DEEP")" \
  "C1 forced install leaves the target unchanged"
t_eq "$DEEP_OUT_BEFORE" "$(snapshot "$DEEP_OUT")" \
  "C1 forced install leaves the outside directory unchanged"
t_true "C1 the symlinked ancestor remains a symlink" test -L "$DEEP/.agents"

# --- An update refuses a destination added under an existing symlinked parent. ---
UPDATE="$TMP_BASE/update"
UPDATE_OUT="$TMP_BASE/update-outside"
mkdir -p "$UPDATE" "$UPDATE_OUT"
"$CLI" "$UPDATE" --profile minimal --no-hooks >"$TMP_BASE/update-install.out" 2>&1
t_eq "0" "$?" "update fixture install succeeds"
UPDATE_MANIFEST_HASH="$(t_hash_file "$UPDATE/.agentic/manifest.json")"
mv "$UPDATE/docs" "$UPDATE/docs-installed"
ln -s "$UPDATE_OUT" "$UPDATE/docs"
UPDATE_BEFORE="$(snapshot "$UPDATE")"
UPDATE_OUT_BEFORE="$(snapshot "$UPDATE_OUT")"

UPDATE_DRY="$TMP_BASE/update-dry.out"
"$CLI" "$UPDATE" --update --dry-run --no-hooks >"$UPDATE_DRY" 2>&1
t_eq "5" "$?" "update dry-run exits 5 for a symlinked parent"
t_file_has "$UPDATE_DRY" "CONFLICT_HARD" "update dry-run records a hard conflict"
t_file_has "$UPDATE_DRY" "docs/TASKS.md" "update dry-run names the affected destination"
t_eq "$UPDATE_BEFORE" "$(snapshot "$UPDATE")" "update dry-run leaves the target unchanged"
t_eq "$UPDATE_OUT_BEFORE" "$(snapshot "$UPDATE_OUT")" \
  "update dry-run leaves the symlink target unchanged"

UPDATE_REAL="$TMP_BASE/update-real.out"
"$CLI" "$UPDATE" --update --no-hooks >"$UPDATE_REAL" 2>&1
t_eq "5" "$?" "real update exits 5 for a symlinked parent"
t_eq "$(conflict_verdict "$UPDATE_DRY")" "$(conflict_verdict "$UPDATE_REAL")" \
  "update dry-run and real update report identical hard conflicts"
t_eq "$UPDATE_BEFORE" "$(snapshot "$UPDATE")" "real update leaves the target unchanged"
t_eq "$UPDATE_OUT_BEFORE" "$(snapshot "$UPDATE_OUT")" \
  "real update leaves the symlink target unchanged"
t_eq "$UPDATE_MANIFEST_HASH" "$(t_hash_file "$UPDATE/.agentic/manifest.json")" \
  "real update leaves the installed manifest unchanged"

UPDATE_FORCE="$TMP_BASE/update-force.out"
"$CLI" "$UPDATE" --update --force --no-hooks >"$UPDATE_FORCE" 2>&1
t_eq "5" "$?" "forced update cannot bypass a symlinked parent"
t_eq "$UPDATE_BEFORE" "$(snapshot "$UPDATE")" \
  "forced update leaves the target unchanged"
t_eq "$UPDATE_OUT_BEFORE" "$(snapshot "$UPDATE_OUT")" \
  "forced update leaves the symlink target unchanged"

# --- C2: an existing destination under a symlinked parent is rejected on update. ---
UPDATE_EXISTING="$TMP_BASE/update-existing"
UPDATE_EXISTING_OUT="$TMP_BASE/update-existing-outside"
mkdir -p "$UPDATE_EXISTING" "$UPDATE_EXISTING_OUT"
"$CLI" "$UPDATE_EXISTING" --profile minimal --no-hooks \
  >"$TMP_BASE/update-existing-install.out" 2>&1
t_eq "0" "$?" "C2 update-existing fixture install succeeds"
UPDATE_EXISTING_MANIFEST_HASH="$(t_hash_file "$UPDATE_EXISTING/.agentic/manifest.json")"
mv "$UPDATE_EXISTING/docs" "$UPDATE_EXISTING/docs-installed"
cp "$UPDATE_EXISTING/docs-installed/TASKS.md" \
  "$UPDATE_EXISTING/docs-installed/PROJECT_PROFILE.md" "$UPDATE_EXISTING_OUT/"
ln -s "$UPDATE_EXISTING_OUT" "$UPDATE_EXISTING/docs"
UPDATE_EXISTING_BEFORE="$(snapshot "$UPDATE_EXISTING")"
UPDATE_EXISTING_OUT_BEFORE="$(snapshot "$UPDATE_EXISTING_OUT")"

UPDATE_EXISTING_DRY="$TMP_BASE/update-existing-dry.out"
"$CLI" "$UPDATE_EXISTING" --update --dry-run --no-hooks >"$UPDATE_EXISTING_DRY" 2>&1
t_eq "5" "$?" "C2 update dry-run exits 5 for an existing destination under a symlinked parent"
t_file_has "$UPDATE_EXISTING_DRY" "CONFLICT_HARD" "C2 update dry-run records a hard conflict"
t_file_has "$UPDATE_EXISTING_DRY" "docs/TASKS.md" \
  "C2 update dry-run names the existing destination"
t_file_has "$UPDATE_EXISTING_DRY" "reason: symlink in destination path" \
  "C2 update dry-run reports the symlinked-parent reason"
t_eq "$UPDATE_EXISTING_BEFORE" "$(snapshot "$UPDATE_EXISTING")" \
  "C2 update dry-run leaves the target unchanged"
t_eq "$UPDATE_EXISTING_OUT_BEFORE" "$(snapshot "$UPDATE_EXISTING_OUT")" \
  "C2 update dry-run leaves the outside destination unchanged"

UPDATE_EXISTING_REAL="$TMP_BASE/update-existing-real.out"
"$CLI" "$UPDATE_EXISTING" --update --no-hooks >"$UPDATE_EXISTING_REAL" 2>&1
t_eq "5" "$?" "C2 real update exits 5 for an existing destination under a symlinked parent"
t_file_has "$UPDATE_EXISTING_REAL" "CONFLICT_HARD" "C2 real update records a hard conflict"
t_eq "$(conflict_verdict "$UPDATE_EXISTING_DRY")" \
  "$(conflict_verdict "$UPDATE_EXISTING_REAL")" \
  "C2 update dry-run and real update report identical hard conflicts"
t_eq "$UPDATE_EXISTING_BEFORE" "$(snapshot "$UPDATE_EXISTING")" \
  "C2 real update leaves the target unchanged"
t_eq "$UPDATE_EXISTING_OUT_BEFORE" "$(snapshot "$UPDATE_EXISTING_OUT")" \
  "C2 real update leaves the outside destination unchanged"
t_eq "$UPDATE_EXISTING_MANIFEST_HASH" \
  "$(t_hash_file "$UPDATE_EXISTING/.agentic/manifest.json")" \
  "C2 real update leaves the installed manifest unchanged"

UPDATE_EXISTING_FORCE="$TMP_BASE/update-existing-force.out"
"$CLI" "$UPDATE_EXISTING" --update --force --no-hooks >"$UPDATE_EXISTING_FORCE" 2>&1
t_eq "5" "$?" "C2 forced update cannot bypass an existing destination under a symlinked parent"
t_file_has "$UPDATE_EXISTING_FORCE" "CONFLICT_HARD" \
  "C2 forced update still records the hard conflict"
t_eq "$UPDATE_EXISTING_BEFORE" "$(snapshot "$UPDATE_EXISTING")" \
  "C2 forced update leaves the target unchanged"
t_eq "$UPDATE_EXISTING_OUT_BEFORE" "$(snapshot "$UPDATE_EXISTING_OUT")" \
  "C2 forced update leaves the outside destination unchanged"
t_eq "$UPDATE_EXISTING_MANIFEST_HASH" \
  "$(t_hash_file "$UPDATE_EXISTING/.agentic/manifest.json")" \
  "C2 forced update leaves the installed manifest unchanged"

# --- Orphan reconciliation cannot be redirected through a symlinked parent. ---
ORPHAN="$TMP_BASE/orphan"
ORPHAN_OUT="$TMP_BASE/orphan-outside"
mkdir -p "$ORPHAN" "$ORPHAN_OUT"
"$CLI" "$ORPHAN" --full --no-hooks >"$TMP_BASE/orphan-install.out" 2>&1
t_eq "0" "$?" "orphan fixture full install succeeds"
mv "$ORPHAN/.github" "$ORPHAN/.github-installed"
ln -s "$ORPHAN_OUT" "$ORPHAN/.github"
ORPHAN_BEFORE="$(snapshot "$ORPHAN")"
ORPHAN_OUT_BEFORE="$(snapshot "$ORPHAN_OUT")"

ORPHAN_DRY="$TMP_BASE/orphan-dry.out"
"$CLI" "$ORPHAN" --update --profile core --dry-run --no-hooks >"$ORPHAN_DRY" 2>&1
t_eq "5" "$?" "orphan dry-run exits 5 for a symlinked parent"
t_file_has "$ORPHAN_DRY" ".github/dependabot.yml" \
  "orphan dry-run names the recorded orphan"
t_file_has "$ORPHAN_DRY" "symlink in recorded path" \
  "orphan dry-run reports the symlinked recorded path"
t_eq "$ORPHAN_BEFORE" "$(snapshot "$ORPHAN")" \
  "orphan dry-run leaves the target unchanged"
t_eq "$ORPHAN_OUT_BEFORE" "$(snapshot "$ORPHAN_OUT")" \
  "orphan dry-run leaves the symlink target unchanged"

ORPHAN_REAL="$TMP_BASE/orphan-real.out"
"$CLI" "$ORPHAN" --update --profile core --no-hooks >"$ORPHAN_REAL" 2>&1
t_eq "5" "$?" "real orphan update exits 5 for a symlinked parent"
t_eq "$(conflict_verdict "$ORPHAN_DRY")" "$(conflict_verdict "$ORPHAN_REAL")" \
  "orphan dry-run and real update report identical hard conflicts"
t_eq "$ORPHAN_BEFORE" "$(snapshot "$ORPHAN")" \
  "real orphan update leaves the target unchanged"
t_eq "$ORPHAN_OUT_BEFORE" "$(snapshot "$ORPHAN_OUT")" \
  "real orphan update leaves the symlink target unchanged"

ORPHAN_FORCE="$TMP_BASE/orphan-force.out"
"$CLI" "$ORPHAN" --update --profile core --force --no-hooks >"$ORPHAN_FORCE" 2>&1
t_eq "5" "$?" "forced orphan update cannot bypass a symlinked parent"
t_eq "$ORPHAN_BEFORE" "$(snapshot "$ORPHAN")" \
  "forced orphan update leaves the target unchanged"
t_eq "$ORPHAN_OUT_BEFORE" "$(snapshot "$ORPHAN_OUT")" \
  "forced orphan update leaves the symlink target unchanged"

# --- A final-file symlink keeps its existing soft conflict behavior. ---
FINAL="$TMP_BASE/final-symlink"
FINAL_OUTSIDE="$TMP_BASE/final-outside.md"
mkdir -p "$FINAL/docs"
printf 'OUTSIDE CONTENT\n' > "$FINAL_OUTSIDE"
ln -s "$FINAL_OUTSIDE" "$FINAL/docs/TASKS.md"
FINAL_BEFORE="$(snapshot "$FINAL")"
FINAL_OUTSIDE_HASH="$(t_hash_file "$FINAL_OUTSIDE")"
FINAL_DRY="$TMP_BASE/final-dry.out"
"$CLI" "$FINAL" --profile minimal --dry-run --no-hooks >"$FINAL_DRY" 2>&1
t_eq "5" "$?" "a final-file symlink remains a conflict"
t_file_has "$FINAL_DRY" "destination is a symlink" \
  "a final-file symlink keeps its specific reason"
t_eq "$FINAL_BEFORE" "$(snapshot "$FINAL")" \
  "a final-file symlink performs zero mutation"
t_eq "$FINAL_OUTSIDE_HASH" "$(t_hash_file "$FINAL_OUTSIDE")" \
  "a final-file symlink leaves its target bytes unchanged"
t_false "a final-file symlink creates no state directory" test -e "$FINAL/.agentic"

# --- A symlinked installed SKILL.md is a hard conflict that --force cannot bypass. ---
SKILL_SYM="$TMP_BASE/skill-symlink"
SKILL_OUTSIDE="$TMP_BASE/skill-outside.md"
mkdir -p "$SKILL_SYM/.agents/skills/backend-api"
printf 'OUTSIDE SKILL\n' > "$SKILL_OUTSIDE"
ln -s "$SKILL_OUTSIDE" "$SKILL_SYM/.agents/skills/backend-api/SKILL.md"
SKILL_BEFORE="$(snapshot "$SKILL_SYM")"
SKILL_OUT_HASH="$(t_hash_file "$SKILL_OUTSIDE")"
SKILL_DRY="$TMP_BASE/skill-dry.out"
"$CLI" "$SKILL_SYM" --profile core --dry-run --no-hooks >"$SKILL_DRY" 2>&1
t_eq "5" "$?" "a symlinked SKILL.md is a hard conflict"
t_file_has "$SKILL_DRY" "skill destination is a symlink" \
  "a symlinked SKILL.md keeps its specific reason"
SKILL_REAL="$TMP_BASE/skill-real.out"
"$CLI" "$SKILL_SYM" --profile core --force --no-hooks >"$SKILL_REAL" 2>&1
t_eq "5" "$?" "--force cannot bypass a symlinked SKILL.md"
t_eq "$SKILL_BEFORE" "$(snapshot "$SKILL_SYM")" \
  "a symlinked SKILL.md performs zero mutation"
t_eq "$SKILL_OUT_HASH" "$(t_hash_file "$SKILL_OUTSIDE")" \
  "a symlinked SKILL.md leaves its target bytes unchanged"

# --- A symlinked skill directory is rejected before planning the file. ---
SKILL_DIR_SYM="$TMP_BASE/skill-dir-symlink"
SKILL_DIR_OUT="$TMP_BASE/skill-dir-outside"
mkdir -p "$SKILL_DIR_SYM/.agents/skills" "$SKILL_DIR_OUT"
printf 'OUTSIDE SKILL DIR\n' > "$SKILL_DIR_OUT/SKILL.md"
ln -s "$SKILL_DIR_OUT" "$SKILL_DIR_SYM/.agents/skills/backend-api"
SKILL_DIR_BEFORE="$(snapshot "$SKILL_DIR_SYM")"
SKILL_DIR_OUT_BEFORE="$(snapshot "$SKILL_DIR_OUT")"
SKILL_DIR_RC="$TMP_BASE/skill-dir.out"
"$CLI" "$SKILL_DIR_SYM" --profile core --force --no-hooks >"$SKILL_DIR_RC" 2>&1
t_eq "5" "$?" "a symlinked skill directory is a hard conflict"
t_file_has "$SKILL_DIR_RC" "symlink in destination path" \
  "a symlinked skill directory reports the parent-symlink reason"
t_eq "$SKILL_DIR_BEFORE" "$(snapshot "$SKILL_DIR_SYM")" \
  "a symlinked skill directory leaves the target unchanged"
t_eq "$SKILL_DIR_OUT_BEFORE" "$(snapshot "$SKILL_DIR_OUT")" \
  "a symlinked skill directory leaves the outside directory unchanged"

# --- A symlinked .agentic directory still fails closed without mutation. ---
STATE="$TMP_BASE/state-symlink"
STATE_OUT="$TMP_BASE/state-outside"
mkdir -p "$STATE" "$STATE_OUT"
ln -s "$STATE_OUT" "$STATE/.agentic"
STATE_BEFORE="$(snapshot "$STATE")"
STATE_OUT_BEFORE="$(snapshot "$STATE_OUT")"
STATE_OUT_RC="$TMP_BASE/state-symlink.out"
"$CLI" "$STATE" --profile minimal --no-hooks >"$STATE_OUT_RC" 2>&1
t_eq "1" "$?" "a symlinked .agentic still fails closed"
t_file_has "$STATE_OUT_RC" "state directory is a symlink" \
  "a symlinked .agentic reports its specific reason"
t_eq "$STATE_BEFORE" "$(snapshot "$STATE")" \
  "a symlinked .agentic leaves the target unchanged"
t_eq "$STATE_OUT_BEFORE" "$(snapshot "$STATE_OUT")" \
  "a symlinked .agentic leaves the outside directory unchanged"

# --- A regular destination tree is unaffected. ---
REGULAR="$TMP_BASE/regular"
mkdir -p "$REGULAR"
"$CLI" "$REGULAR" --profile minimal --no-hooks >"$TMP_BASE/regular.out" 2>&1
t_eq "0" "$?" "a regular non-symlink target still installs"
t_true "docs remains a real directory" test -d "$REGULAR/docs"
t_false "docs is not a symlink" test -L "$REGULAR/docs"
t_true "the installed task ledger exists" test -f "$REGULAR/docs/TASKS.md"
t_true "the installed manifest exists" test -f "$REGULAR/.agentic/manifest.json"

t_summary
