#!/usr/bin/env bash
# P8 integration gate: declaration-only opt-in, stickiness, and no execution.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-tools.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

IDS=(graphify superpowers taste-skill ui-ux-pro-max)

output_has() {
  local needle="$1" label="$2" output="$3"
  if [[ "$output" == *"$needle"* ]]; then t_pass "$label"; else
    t_fail "$label (missing '$needle'; output: $output)"
  fi
}

output_lacks() {
  local needle="$1" label="$2" output="$3"
  if [[ "$output" == *"$needle"* ]]; then
    t_fail "$label (unexpected '$needle'; output: $output)"
  else
    t_pass "$label"
  fi
}

# --- --list-integrations is read-only and describes all four tools. ---
LIST="$TMP_BASE/list"
BEFORE="$(cd "$ROOT" && find . -type f -print | LC_ALL=C sort)"
t_status 0 "--list-integrations succeeds" "$CLI" --list-integrations
"$CLI" --list-integrations > "$LIST" 2>&1
t_eq "$BEFORE" "$(cd "$ROOT" && find . -type f -print | LC_ALL=C sort)" \
  "--list-integrations writes no files"
output_has "declaration only; never auto-installed" \
  "listing says integrations are declaration only" "$(cat "$LIST")"
output_has "Opt in with: agentic-init --with <id>" \
  "listing gives explicit opt-in syntax" "$(cat "$LIST")"
for id in ${IDS[@]+"${IDS[@]}"}; do
  output_has "- $id —" "listing includes $id" "$(cat "$LIST")"
done

# --- Installation with all four opt-ins never runs external tools. ---
TARGET="$TMP_BASE/target"
mkdir -p "$TARGET" "$TMP_BASE/shim"
for tool in uv pip pip3 npx npm node python python3 uipro graphify; do
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s" >> "%s/tool.log"\nexit 99\n' \
    "$tool" "$TMP_BASE" > "$TMP_BASE/shim/$tool"
  chmod +x "$TMP_BASE/shim/$tool"
done
TOOL_ARGS=()
for id in ${IDS[@]+"${IDS[@]}"}; do TOOL_ARGS+=(--with "$id"); done
t_status 0 "install accepts all four opt-ins" \
  env PATH="$TMP_BASE/shim:$PATH" "$CLI" "$TARGET" --no-hooks ${TOOL_ARGS[@]+"${TOOL_ARGS[@]}"}
if [[ -e "$TMP_BASE/tool.log" ]]; then
  t_fail "no optional tool is executed (log: $(cat "$TMP_BASE/tool.log"))"
else
  t_pass "no optional tool is executed"
fi
for id in ${IDS[@]+"${IDS[@]}"}; do
  output_has "\"integration\":\"$id\"" \
    "manifest records $id" "$(cat "$TARGET/.agentic/manifest.json")"
  output_has "## $id —" \
    "advisory document describes $id" "$(cat "$TARGET/.agentic/INTEGRATIONS.md")"
done
t_output_has "integrations=4 (declaration only)" \
  "status reports four declaration-only integrations" "$CLI" --status "$TARGET"
output_has "does not download, install, or run these tools" \
  "advisory document states the boundary" "$(cat "$TARGET/.agentic/INTEGRATIONS.md")"
output_has "never grants permission to install or" \
  "advisory document denies implicit permission" "$(cat "$TARGET/.agentic/INTEGRATIONS.md")"

# --- The opt-ins never leak into canonical instruction or quality files. ---
CANONICAL_OUTPUT="$(cat "$TARGET/AGENTS.md" "$TARGET/docs/TASKS.md" "$TARGET/.agent/quality.conf")"
for id in ${IDS[@]+"${IDS[@]}"}; do
  output_lacks "$id" "$id is absent from canonical files" "$CANONICAL_OUTPUT"
done
output_lacks "uipro" "uipro is absent from canonical files" "$CANONICAL_OUTPUT"

# --- Invalid opt-ins are rejected before any write. ---
BEFORE_TARGET="$(t_snapshot_tree "$TARGET")"
t_status 2 "unknown integration id is rejected" \
  "$CLI" "$TARGET" --with bogus --no-hooks
t_status 2 "duplicate integration id is rejected" \
  "$CLI" "$TARGET" --with graphify --with graphify --no-hooks
t_status 2 "--with without a value is rejected" "$CLI" "$TARGET" --with
t_status 2 "--with cannot be combined with --clear-integrations" \
  "$CLI" "$TARGET" --clear-integrations --with graphify --no-hooks
t_eq "$BEFORE_TARGET" "$(t_snapshot_tree "$TARGET")" \
  "invalid opt-ins write nothing"

# --- Declarations are sticky across updates and explicit to clear. ---
t_status 0 "update without --with keeps the declarations" \
  env PATH="$TMP_BASE/shim:$PATH" "$CLI" --update "$TARGET"
t_output_has "integrations=4 (declaration only)" \
  "sticky update still reports four integrations" "$CLI" --status "$TARGET"
if [[ -e "$TMP_BASE/tool.log" ]]; then
  t_fail "sticky update executes no optional tool"
else
  t_pass "sticky update executes no optional tool"
fi
t_status 0 "--clear-integrations removes declarations" \
  "$CLI" --update --clear-integrations "$TARGET"
t_output_has "integrations=0 (declaration only)" \
  "cleared update reports no integrations" "$CLI" --status "$TARGET"
t_false "advisory document is removed when declarations are cleared" \
  test -f "$TARGET/.agentic/INTEGRATIONS.md"

t_summary
