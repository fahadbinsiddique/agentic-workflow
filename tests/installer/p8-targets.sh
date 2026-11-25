#!/usr/bin/env bash
# P8 target-path gate: invalid paths, symlinked targets, spaces, and --.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-targets.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

# --- Missing targets are preflight failures for every action. ---
MISSING="$TMP_BASE/does-not-exist"
t_status 4 "install rejects a missing target" "$CLI" "$MISSING" --no-hooks
t_status 4 "dry-run rejects a missing target" "$CLI" "$MISSING" --dry-run --no-hooks
t_status 4 "status rejects a missing target" "$CLI" --status "$MISSING"
t_status 4 "detect rejects a missing target" "$CLI" --detect "$MISSING"
t_status 4 "update rejects a missing target" "$CLI" --update "$MISSING"
t_status 4 "remove rejects a missing target" "$CLI" --remove "$MISSING"
t_false "missing target is not created" test -e "$MISSING"

# --- A regular file is not a valid target. ---
FILE_TARGET="$TMP_BASE/a-file"
printf 'not a directory\n' > "$FILE_TARGET"
FILE_BEFORE="$(cat "$FILE_TARGET")"
t_status 4 "install rejects a file target" "$CLI" "$FILE_TARGET" --no-hooks
t_status 4 "status rejects a file target" "$CLI" --status "$FILE_TARGET"
t_status 4 "detect rejects a file target" "$CLI" --detect "$FILE_TARGET"
t_eq "$FILE_BEFORE" "$(cat "$FILE_TARGET")" "invalid target file is unchanged"

# --- A target directory whose name contains spaces works end to end. ---
SPACED="$TMP_BASE/project with spaces"
mkdir -p "$SPACED"
t_status 0 "install accepts a path with spaces" "$CLI" "$SPACED" --no-hooks
t_output_has "installed" "status reports an installed spaced target" "$CLI" --status "$SPACED"
t_status 0 "remove accepts a path with spaces" "$CLI" --remove "$SPACED"
t_false "spaced removal deletes its manifest" test -f "$SPACED/.agentic/manifest.json"
t_true "spaced target directory itself survives" test -d "$SPACED"

# --- A symlinked target resolves to the real directory without escaping. ---
REAL="$TMP_BASE/real-target"
LINK="$TMP_BASE/link-target"
mkdir -p "$REAL"
ln -s "$REAL" "$LINK"
t_status 0 "install accepts a symlinked target directory" "$CLI" "$LINK" --no-hooks
t_true "symlink remains a symlink after install" test -L "$LINK"
t_true "manifest is written inside the resolved target" \
  test -f "$REAL/.agentic/manifest.json"
t_false "no manifest is written beside the symlink" \
  test -f "$TMP_BASE/.agentic/manifest.json"
t_status 0 "remove accepts a symlinked target directory" "$CLI" --remove "$LINK"
t_false "resolved manifest is removed" test -f "$REAL/.agentic/manifest.json"
t_true "symlink remains a symlink after removal" test -L "$LINK"

# --- The -- separator handles a relative target that starts with a dash. ---
DASH_DIR="$TMP_BASE/-flag-target"
mkdir -p "$DASH_DIR"
t_status 0 "-- accepts a dash-prefixed relative target" \
  bash -c 'cd "$1" && exec "$2" --dry-run --no-hooks -- -flag-target' _ "$TMP_BASE" "$CLI"
t_status 2 "a dash-prefixed target without -- is an option error" \
  bash -c 'cd "$1" && exec "$2" -flag-target --no-hooks' _ "$TMP_BASE" "$CLI"
t_status 0 "-- also accepts an absolute target containing a dash" \
  "$CLI" --dry-run --no-hooks -- "$DASH_DIR"
t_status 2 "multiple targets remain a usage error" \
  "$CLI" "$REAL" "$DASH_DIR" --no-hooks
t_status 2 "unknown options remain a usage error" \
  "$CLI" "$REAL" --not-an-option
t_status 2 "a profile without a value is a usage error" \
  "$CLI" "$REAL" --profile

t_summary
