#!/usr/bin/env bash
# Unit tests for the P2 library foundation. No CLI invocation, no network.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh
# shellcheck source=../../lib/validator.sh
source lib/validator.sh
# shellcheck source=../../lib/profiles.sh
source lib/profiles.sh
# shellcheck source=../../lib/backup.sh
source lib/backup.sh
# shellcheck source=../../lib/manifest.sh
source lib/manifest.sh
# shellcheck source=../../lib/skills.sh
source lib/skills.sh
# shellcheck source=../../lib/render.sh
source lib/render.sh
# shellcheck source=../../lib/merge.sh
source lib/merge.sh
# shellcheck source=../../lib/hooks.sh
source lib/hooks.sh
# shellcheck source=../../lib/integrations.sh
source lib/integrations.sh
# shellcheck source=../../lib/journal.sh
source lib/journal.sh
# shellcheck source=../../lib/installer.sh
source lib/installer.sh

TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-lib.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

t_eq "0" "$AI_EXIT_OK" "exit code constants: OK"
t_eq "2" "$AI_EXIT_USAGE" "exit code constants: USAGE"
t_eq "3" "$AI_EXIT_NOT_IMPLEMENTED" "exit code constants: NOT_IMPLEMENTED"
t_eq "4" "$AI_EXIT_PREFLIGHT" "exit code constants: PREFLIGHT"

t_eq "0.1.0" "$(ai_read_version "$ROOT")" "ai_read_version reads VERSION"
if ai_read_version "$TMP_BASE" >/dev/null 2>&1; then
  t_fail "ai_read_version fails without VERSION"
else
  t_pass "ai_read_version fails without VERSION"
fi

printf 'alpha\n' > "$TMP_BASE/orig.txt"
hash="$(ai_hash_file "$TMP_BASE/orig.txt")"
if [[ "$hash" =~ ^[0-9a-f]{64}$ ]]; then
  t_pass "ai_hash_file returns a 64-char SHA-256"
else
  t_fail "ai_hash_file returns a 64-char SHA-256 (got '$hash')"
fi
cp "$TMP_BASE/orig.txt" "$TMP_BASE/copy.txt"
t_eq "$hash" "$(ai_hash_file "$TMP_BASE/copy.txt")" "identical files hash identically"
printf 'beta\n' > "$TMP_BASE/changed.txt"
if [[ "$hash" != "$(ai_hash_file "$TMP_BASE/changed.txt")" ]]; then
  t_pass "different files hash differently"
else
  t_fail "different files hash differently"
fi

t_true "ai_safe_relative accepts a normal path" ai_safe_relative "docs/TASKS.md"
t_true "ai_safe_relative accepts a single filename" ai_safe_relative "AGENTS.md"
if ai_safe_relative "/etc/passwd"; then t_fail "ai_safe_relative rejects absolute paths"; else t_pass "ai_safe_relative rejects absolute paths"; fi
if ai_safe_relative "../escape"; then t_fail "ai_safe_relative rejects parent traversal"; else t_pass "ai_safe_relative rejects parent traversal"; fi
if ai_safe_relative "a/../b"; then t_fail "ai_safe_relative rejects embedded traversal"; else t_pass "ai_safe_relative rejects embedded traversal"; fi
if ai_safe_relative ""; then t_fail "ai_safe_relative rejects empty input"; else t_pass "ai_safe_relative rejects empty input"; fi

# Positive and negative framework integrity coverage.
t_true "ai_validate_framework accepts the source tree" ai_validate_framework "$ROOT"
BROKEN="$TMP_BASE/broken-framework"
mkdir -p "$BROKEN/bin" "$BROKEN/lib" "$BROKEN/framework/core" \
  "$BROKEN/framework/docs" "$BROKEN/tests/structure"
cp -R "$ROOT/bin/." "$BROKEN/bin/"
cp -R "$ROOT/lib/." "$BROKEN/lib/"
printf '0.1.0-dev\n' > "$BROKEN/VERSION"
: > "$BROKEN/lib/backup.sh"
: > "$BROKEN/framework/core/AGENTS.md"
: > "$BROKEN/framework/docs/AGENT_WORKFLOW.md"
: > "$BROKEN/tests/structure/p1-structure.sh"
chmod +x "$BROKEN/bin/agentic-init"
if ai_validate_framework "$BROKEN" >/dev/null 2>&1; then
  t_fail "ai_validate_framework rejects an incomplete tree"
else
  t_pass "ai_validate_framework rejects an incomplete tree"
fi

t_true "ai_validate_target accepts an existing directory" ai_validate_target "$TMP_BASE"
if ai_validate_target "$TMP_BASE/absent"; then t_fail "ai_validate_target rejects missing paths"; else t_pass "ai_validate_target rejects missing paths"; fi
printf 'not a directory\n' > "$TMP_BASE/a-file"
if ai_validate_target "$TMP_BASE/a-file"; then t_fail "ai_validate_target rejects files"; else t_pass "ai_validate_target rejects files"; fi

t_eq "not-installed" "$(ai_install_state "$TMP_BASE")" "install state: fresh target"
mkdir -p "$TMP_BASE/.agentic"
t_eq "unknown" "$(ai_install_state "$TMP_BASE")" "install state: state dir without manifest"
: > "$TMP_BASE/.agentic/manifest.json"
t_eq "installed" "$(ai_install_state "$TMP_BASE")" "install state: manifest present"
DANGLING="$TMP_BASE/dangling-state"
mkdir -p "$DANGLING"
ln -s "$TMP_BASE/does-not-exist" "$DANGLING/.agentic"
t_eq "unknown" "$(ai_install_state "$DANGLING")" "install state: dangling state symlink"

for profile in minimal core full enterprise; do
  t_eq "$profile" "$(ai_resolve_profile "$profile")" "ai_resolve_profile accepts $profile"
done
if ai_resolve_profile "bogus" >/dev/null; then t_fail "ai_resolve_profile rejects unknown profiles"; else t_pass "ai_resolve_profile rejects unknown profiles"; fi

SRC_MANIFEST="$(ai_load_source_manifest "$ROOT")"
t_true "source manifest loads" test -s "$SRC_MANIFEST"
t_true "source manifest entries validate" ai_validate_source_entries "$ROOT" "$SRC_MANIFEST"
t_true "integration registry parses" ai_integration_entries "$(ai_integrations_manifest_path "$ROOT")" >/dev/null

PLAN_TARGET="$TMP_BASE/plan-target"
mkdir -p "$PLAN_TARGET"
t_true "plan temp dir initializes" ai_plan_init
t_true "plan builds for core profile" ai_plan_install "$ROOT" "$PLAN_TARGET" core 0.1.0-dev 2026-11-25 0 ""
t_output_has "CREATE|managed|AGENTS.md" "plan contains the managed AGENTS.md entry" ai_plan_records
t_eq "0" "$(ai_count_action CONFLICT)" "fresh target has no conflicts"
t_status 0 "ai_install completes on a fresh target" ai_install "$ROOT" "$PLAN_TARGET" core 0.1.0-dev 2026-11-25 "" 0
t_eq "installed" "$(ai_install_state "$PLAN_TARGET")" "install writes a manifest"
t_eq "0.1.0-dev" "$(ai_manifest_field "$PLAN_TARGET" framework_version)" "manifest records framework version"
ai_plan_cleanup

BK_TARGET="$TMP_BASE/backup-target"
mkdir -p "$BK_TARGET/docs"
printf 'original content\n' > "$BK_TARGET/docs/TASKS.md"
BK_DIR="$BK_TARGET/.agentic/backups/one"
backup_path="$(ai_create_backup "$BK_TARGET" "docs/TASKS.md" "$BK_DIR")"
rc=$?
t_eq "0" "$rc" "ai_create_backup succeeds for a valid relative file"
if [[ -f "$backup_path" ]]; then t_pass "ai_create_backup writes the backup file"; else t_fail "ai_create_backup writes the backup file"; fi
if ai_verify_backup "$BK_TARGET/docs/TASKS.md" "$backup_path"; then t_pass "ai_verify_backup confirms identical hashes"; else t_fail "ai_verify_backup confirms identical hashes"; fi
printf 'tampered\n' > "$backup_path"
if ai_verify_backup "$BK_TARGET/docs/TASKS.md" "$backup_path"; then t_fail "ai_verify_backup detects tampering"; else t_pass "ai_verify_backup detects tampering"; fi
if ai_create_backup "$BK_TARGET" "../escape.txt" "$BK_DIR" >/dev/null 2>&1; then t_fail "ai_create_backup rejects traversal"; else t_pass "ai_create_backup rejects traversal"; fi
if ai_create_backup "$BK_TARGET" "docs/missing.md" "$BK_DIR" >/dev/null 2>&1; then t_fail "ai_create_backup rejects missing files"; else t_pass "ai_create_backup rejects missing files"; fi

ESCAPE="$TMP_BASE/escape-dir"
mkdir -p "$ESCAPE"
printf 'secret\n' > "$ESCAPE/leak.txt"

# Containment is validated before any directory is created.
OUTSIDE_BK="$TMP_BASE/outside-backups"
if ai_create_backup "$BK_TARGET" "docs/TASKS.md" "$OUTSIDE_BK" >/dev/null 2>&1; then
  t_fail "ai_create_backup rejects an outside backup directory"
else
  t_pass "ai_create_backup rejects an outside backup directory"
fi
if [[ -e "$OUTSIDE_BK" ]]; then
  t_fail "rejected backup directory is not created"
else
  t_pass "rejected backup directory is not created"
fi

# A symlinked state root must be rejected before creating directories outside.
SYM_TARGET="$TMP_BASE/symlink-state-target"
mkdir -p "$SYM_TARGET"
printf 'state\n' > "$SYM_TARGET/state.txt"
ln -s "$ESCAPE" "$SYM_TARGET/.agentic"
if ai_create_backup "$SYM_TARGET" "state.txt" "$(ai_backup_root "$SYM_TARGET")" >/dev/null 2>&1; then
  t_fail "ai_create_backup rejects a symlinked state root"
else
  t_pass "ai_create_backup rejects a symlinked state root"
fi
if [[ -e "$ESCAPE/backups" ]]; then
  t_fail "symlinked state root causes no outside writes"
else
  t_pass "symlinked state root causes no outside writes"
fi

# Symlinked path components must not redirect reads or writes.
ln -s "$ESCAPE" "$BK_TARGET/linked"
if ai_create_backup "$BK_TARGET" "linked/leak.txt" "$BK_DIR" >/dev/null 2>&1; then
  t_fail "ai_create_backup rejects a symlinked source component"
else
  t_pass "ai_create_backup rejects a symlinked source component"
fi
printf 'other\n' > "$BK_TARGET/other.txt"
ln -s "$ESCAPE/leak.txt" "$BK_DIR/other.txt"
if ai_create_backup "$BK_TARGET" "other.txt" "$BK_DIR" >/dev/null 2>&1; then
  t_fail "ai_create_backup rejects a symlinked destination"
else
  t_pass "ai_create_backup rejects a symlinked destination"
fi

t_eq "$BK_TARGET/.agentic/manifest.json" "$(ai_manifest_path "$BK_TARGET")" "ai_manifest_path"
t_eq "$BK_TARGET/.agentic/backups" "$(ai_backup_root "$BK_TARGET")" "ai_backup_root"

# --- Skill catalog validation fails closed on unsafe or malformed sources. ---
SKILL_FIX="$TMP_BASE/skill-source"
mkdir -p "$SKILL_FIX/framework"
cp -R "$ROOT/framework/skills" "$SKILL_FIX/framework/skills"
t_true "canonical skill tree validates" ai_validate_skills "$SKILL_FIX"

mkdir -p "$SKILL_FIX/framework/skills/rogue"
printf '%s\n' '---' 'name: rogue' 'description: not in the catalog' '---' \
  > "$SKILL_FIX/framework/skills/rogue/SKILL.md"
if ai_validate_skills "$SKILL_FIX" >/dev/null 2>&1; then
  t_fail "unknown skill directory is rejected"
else
  t_pass "unknown skill directory is rejected"
fi
rm -rf "$SKILL_FIX/framework/skills/rogue"

mv "$SKILL_FIX/framework/skills/backend-api" "$TMP_BASE/backend-api-real"
ln -s "$TMP_BASE/backend-api-real" "$SKILL_FIX/framework/skills/backend-api"
if ai_validate_skills "$SKILL_FIX" >/dev/null 2>&1; then
  t_fail "symlinked skill directory is rejected"
else
  t_pass "symlinked skill directory is rejected"
fi
rm -f "$SKILL_FIX/framework/skills/backend-api"
mv "$TMP_BASE/backend-api-real" "$SKILL_FIX/framework/skills/backend-api"

mv "$SKILL_FIX/framework/skills/backend-api/SKILL.md" "$TMP_BASE/backend-api-SKILL.md"
ln -s /etc/hostname "$SKILL_FIX/framework/skills/backend-api/SKILL.md"
if ai_validate_skills "$SKILL_FIX" >/dev/null 2>&1; then
  t_fail "symlinked SKILL.md is rejected"
else
  t_pass "symlinked SKILL.md is rejected"
fi
rm -f "$SKILL_FIX/framework/skills/backend-api/SKILL.md"
mv "$TMP_BASE/backend-api-SKILL.md" "$SKILL_FIX/framework/skills/backend-api/SKILL.md"

sed 's/^name: backend-api$/name: not-backend-api/' \
  "$SKILL_FIX/framework/skills/backend-api/SKILL.md" \
  > "$TMP_BASE/skill-meta.md"
mv "$TMP_BASE/skill-meta.md" "$SKILL_FIX/framework/skills/backend-api/SKILL.md"
if ai_validate_skills "$SKILL_FIX" >/dev/null 2>&1; then
  t_fail "mismatched skill metadata is rejected"
else
  t_pass "mismatched skill metadata is rejected"
fi

SKILL_MANIFEST="$TMP_BASE/skill-manifest.json"
printf '%s\n' '{"schema":"1","entries":[' \
  '{"entry":"framework/skills/backend-api/SKILL.md|.agents/skills/backend-api/../../escape/SKILL.md|owned|core|raw"}' \
  ']}' > "$SKILL_MANIFEST"
if ai_validate_skill_entries "$ROOT" "$SKILL_MANIFEST" >/dev/null 2>&1; then
  t_fail "traversing skill destination is rejected"
else
  t_pass "traversing skill destination is rejected"
fi
printf '%s\n' '{"schema":"1","entries":[' \
  '{"entry":"framework/skills/backend-api/SKILL.md|.agents/skills/unknown-skill/SKILL.md|owned|core|raw"}' \
  ']}' > "$SKILL_MANIFEST"
if ai_validate_skill_entries "$ROOT" "$SKILL_MANIFEST" >/dev/null 2>&1; then
  t_fail "unknown skill destination is rejected"
else
  t_pass "unknown skill destination is rejected"
fi
printf '%s\n' '{"schema":"1","entries":[' \
  '{"entry":"framework/agents/architect.md|.agents/skills/backend-api/SKILL.md|owned|core|raw"}' \
  ']}' > "$SKILL_MANIFEST"
if ai_validate_skill_entries "$ROOT" "$SKILL_MANIFEST" >/dev/null 2>&1; then
  t_fail "mismatched skill source is rejected"
else
  t_pass "mismatched skill source is rejected"
fi

t_summary
