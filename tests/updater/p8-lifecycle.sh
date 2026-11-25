#!/usr/bin/env bash
# P8 lifecycle gate: mixed orphans, conflicted downgrade, and injected apply failure.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-lifecycle.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

file_has() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF "$needle" "$file"; then t_pass "$label"; else t_fail "$label"; fi
}

backup_has() {
  local needle="$1" rel="$2" dir="$3" label="$4"
  if grep -qF "$needle" "$dir"/.agentic/backups/*/"$rel" 2>/dev/null; then
    t_pass "$label"
  else
    t_fail "$label"
  fi
}

snapshot() {
  find "$1" -print 2>/dev/null | LC_ALL=C sort
}

output_has() {
  local needle="$1" label="$2" output="$3"
  if [[ "$output" == *"$needle"* ]]; then t_pass "$label"; else
    t_fail "$label (missing '$needle'; output: $output)"
  fi
}

TARGET="$TMP_BASE/lifecycle"
mkdir -p "$TARGET"
printf '# Local notes\n\nKEEP CLAUDE CONTENT\n' > "$TARGET/CLAUDE.md"
t_status 0 "full fixture install succeeds" "$CLI" "$TARGET" --full --no-hooks

# --- A modified owned orphan blocks a downgrade until --force. ---
OWNED_ORPHAN="$TARGET/.agent/templates/plan.md"
printf 'ORPHAN OWNER EDIT\n' >> "$OWNED_ORPHAN"
BEFORE="$(snapshot "$TARGET")"
plan_output="$("$CLI" --update --profile minimal --dry-run "$TARGET" 2>&1)"
t_status 5 "conflicted downgrade dry-run reports a conflict" \
  "$CLI" --update --profile minimal --dry-run "$TARGET"
output_has "ORPHAN_REMOVE" "dry-run lists the owned orphan removal" "$plan_output"
output_has "ORPHAN_STRIP" "dry-run lists the managed orphan strip" "$plan_output"
t_eq "$BEFORE" "$(snapshot "$TARGET")" "conflicted dry-run writes nothing"

t_status 5 "modified owned orphan blocks the real downgrade" \
  "$CLI" --update --profile minimal "$TARGET"
file_has "ORPHAN OWNER EDIT" "$OWNED_ORPHAN" \
  "blocked downgrade preserves the owned orphan"
file_has "agentic-init:begin" "$TARGET/CLAUDE.md" \
  "blocked downgrade preserves the managed block"

t_status 0 "forced downgrade succeeds" \
  "$CLI" --update --profile minimal --force "$TARGET"
t_false "owned orphan is removed after --force" test -f "$OWNED_ORPHAN"
backup_has "ORPHAN OWNER EDIT" ".agent/templates/plan.md" "$TARGET" \
  "modified owned orphan is backed up before removal"
file_has "KEEP CLAUDE CONTENT" "$TARGET/CLAUDE.md" \
  "managed orphan user content survives the strip"
t_false "managed orphan block is stripped" \
  grep -qF "agentic-init:begin" "$TARGET/CLAUDE.md"

# --- Inject one late copy failure during a forced update and verify rollback. ---
t_status 0 "full fixture for rollback succeeds" \
  "$CLI" "$TARGET" --full --no-hooks
printf 'USER TASKS EDIT\n' >> "$TARGET/docs/TASKS.md"
SHIM="$TMP_BASE/shim"
FLAG="$TMP_BASE/cp-failed"
mkdir -p "$SHIM"
cat > "$SHIM/cp" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  if [[ "\$arg" == "$TARGET/docs/TASKS.md" && ! -e "$FLAG" ]]; then
    : > "$FLAG"
    exit 1
  fi
done
exec /bin/cp "\$@"
EOF
chmod +x "$SHIM/cp"
t_status 1 "injected apply failure returns an error" \
  env PATH="$SHIM:$PATH" "$CLI" --update --full --force "$TARGET"
file_has "USER TASKS EDIT" "$TARGET/docs/TASKS.md" \
  "rollback restores the edited owned file"
t_true "manifest survives the failed apply" \
  test -f "$TARGET/.agentic/manifest.json"
t_true "clean forced update succeeds after rollback" \
  "$CLI" --update --full --force "$TARGET"

t_summary
