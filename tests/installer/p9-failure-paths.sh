#!/usr/bin/env bash
# P9 failure-path gate: unwritable targets, modified hooks, hard conflicts, and
# invalid installed manifests must fail before unsafe mutation.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-failure-paths.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

snapshot() {
  t_snapshot_tree "$1"
}

# --- An unwritable target is rejected before any plan or write. ---
if [[ "$(id -u)" -eq 0 ]]; then
  printf 'SKIP: unwritable-target check requires a non-root user\n'
else
  UNWRITABLE="$TMP_BASE/unwritable"
  mkdir -p "$UNWRITABLE"
  printf 'KEEP\n' > "$UNWRITABLE/keep.txt"
  chmod 500 "$UNWRITABLE"
  before="$(snapshot "$UNWRITABLE")"
  t_status 4 "unwritable target fails preflight" "$CLI" "$UNWRITABLE" --no-hooks
  t_eq "$before" "$(snapshot "$UNWRITABLE")" "unwritable target is unchanged"
  t_false "unwritable target receives no state directory" \
    test -e "$UNWRITABLE/.agentic"
  chmod 700 "$UNWRITABLE"
fi

# --- A modified framework hook blocks removal until --force. ---
HOOK_REPO="$TMP_BASE/hook-repo"
git init -q "$HOOK_REPO" >/dev/null 2>&1
t_status 0 "hook fixture install succeeds" "$CLI" "$HOOK_REPO"
HOOK="$HOOK_REPO/.git/hooks/pre-commit"
printf '\n# LOCAL HOOK EDIT\n' >> "$HOOK"
before="$(snapshot "$HOOK_REPO")"
t_status 5 "modified hook blocks removal without --force" "$CLI" --remove "$HOOK_REPO"
t_eq "$before" "$(snapshot "$HOOK_REPO")" "blocked hook removal performs zero mutation"
t_file_has "$HOOK" "LOCAL HOOK EDIT" "modified hook is preserved"
t_true "manifest survives blocked hook removal" \
  test -f "$HOOK_REPO/.agentic/manifest.json"
t_status 0 "forced removal preserves the modified hook" \
  "$CLI" --remove --force "$HOOK_REPO"
t_file_has "$HOOK" "LOCAL HOOK EDIT" "modified hook survives forced removal"
t_false "manifest is removed after forced removal" \
  test -f "$HOOK_REPO/.agentic/manifest.json"

# --- Hard conflicts cannot be bypassed with --force. ---
HARD="$TMP_BASE/hard-conflict"
mkdir -p "$HARD/docs"
printf 'OUTSIDE TARGET\n' > "$TMP_BASE/outside-hard.md"
ln -s "$TMP_BASE/outside-hard.md" "$HARD/docs/TASKS.md"
before="$(snapshot "$HARD")"
t_status 5 "symlink destination is a hard conflict" "$CLI" "$HARD" --no-hooks
t_status 5 "--force cannot bypass a hard conflict" "$CLI" "$HARD" --no-hooks --force
t_eq "$before" "$(snapshot "$HARD")" "hard conflict performs zero mutation"
t_true "hard conflict leaves the symlink intact" test -L "$HARD/docs/TASKS.md"
t_file_has "$TMP_BASE/outside-hard.md" "OUTSIDE TARGET" \
  "hard conflict leaves the symlink target intact"

# --- Invalid installed manifests fail validation before plan or mutation. ---
INVALID="$TMP_BASE/invalid-manifest"
mkdir -p "$INVALID"
t_status 0 "invalid-manifest fixture install succeeds" "$CLI" "$INVALID" --no-hooks
printf '{\n  "schema": "2"\n}\n' > "$INVALID/.agentic/manifest.json"
before="$(snapshot "$INVALID")"
t_status 6 "install rejects an invalid installed manifest" \
  "$CLI" "$INVALID" --no-hooks
t_status 6 "install dry-run rejects an invalid installed manifest" \
  "$CLI" "$INVALID" --dry-run --no-hooks
t_status 6 "update rejects an invalid installed manifest" "$CLI" --update "$INVALID"
t_status 6 "update dry-run rejects an invalid installed manifest" \
  "$CLI" --update --dry-run "$INVALID"
t_status 6 "remove rejects an invalid installed manifest" "$CLI" --remove "$INVALID"
t_status 6 "remove dry-run rejects an invalid installed manifest" \
  "$CLI" --remove --dry-run "$INVALID"
t_eq "$before" "$(snapshot "$INVALID")" "invalid-manifest cases perform zero mutation"
t_file_has "$INVALID/.agentic/manifest.json" '"schema": "2"' \
  "invalid manifest is preserved for operator inspection"

# --- A malformed record is also rejected, not partially applied. ---
MALFORMED="$TMP_BASE/malformed-manifest"
mkdir -p "$MALFORMED"
t_status 0 "malformed-manifest fixture install succeeds" "$CLI" "$MALFORMED" --no-hooks
t_replace_text "$MALFORMED/.agentic/manifest.json" \
  '"file":"AGENTS.md|' '"file":"AGENTS.md'
before="$(snapshot "$MALFORMED")"
t_status 6 "malformed file record fails validation" "$CLI" --update "$MALFORMED"
t_eq "$before" "$(snapshot "$MALFORMED")" "malformed manifest is not rewritten"

t_summary
