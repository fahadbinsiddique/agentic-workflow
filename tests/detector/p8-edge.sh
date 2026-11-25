#!/usr/bin/env bash
# P8 detector edge cases: hybrid stacks, multiple workspace markers, pruning.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-detect.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

snapshot() {
  find "$1" -print 2>/dev/null | LC_ALL=C sort
}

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

# --- A root with several ecosystems and two marker hints stays evidence-only. ---
HYBRID="$TMP_BASE/hybrid"
mkdir -p "$HYBRID/apps/web/src" "$HYBRID/services/api" \
  "$HYBRID/node_modules/evil" "$HYBRID/vendor/bundled" "$HYBRID/.venv/lib"
printf '{\n  "name": "hybrid",\n  "workspaces": ["apps/*"]\n}\n' > "$HYBRID/package.json"
printf '{}\n' > "$HYBRID/tsconfig.json"
printf '[project]\nname = "root"\n' > "$HYBRID/pyproject.toml"
printf 'module example.com/root\n' > "$HYBRID/go.mod"
printf '[workspace]\nmembers = ["crates/*"]\n' > "$HYBRID/Cargo.toml"
printf 'FROM alpine\n' > "$HYBRID/Dockerfile"
printf '{}\n' > "$HYBRID/apps/web/package.json"
printf '{}\n' > "$HYBRID/apps/web/tsconfig.json"
printf '{}\n' > "$HYBRID/apps/web/src/package.json"
printf '[project]\nname = "api"\n' > "$HYBRID/services/api/pyproject.toml"
printf '{}\n' > "$HYBRID/node_modules/evil/package.json"
printf '{}\n' > "$HYBRID/vendor/bundled/package.json"
printf '{}\n' > "$HYBRID/.venv/lib/package.json"

BEFORE="$(snapshot "$HYBRID")"
hybrid_output="$("$CLI" --detect "$HYBRID" 2>&1)"
t_status 0 "hybrid detection succeeds" "$CLI" --detect "$HYBRID"
output_has "Layout: monorepo (confidence: high, workspaces: 2, stacks: 5)" \
  "hybrid layout reports every workspace and stack" "$hybrid_output"
output_has "Workspace marker: high confidence (Cargo.toml,package.json)" \
  "multiple root marker hints are reported" "$hybrid_output"
output_has "Workspace: apps/web - high confidence (score 5, stacks: node)" \
  "first hybrid workspace is reported" "$hybrid_output"
output_has "Workspace: services/api - high confidence (score 3, stacks: python)" \
  "second hybrid workspace is reported" "$hybrid_output"
output_has "Stack: node - Node.js / TypeScript - high confidence (score 10)" \
  "node evidence aggregates across root and workspace" "$hybrid_output"
output_has "Stack: python - Python - high confidence (score 6)" \
  "python evidence aggregates across root and workspace" "$hybrid_output"
output_has "Stack: go - Go - high confidence (score 3)" \
  "go evidence is reported" "$hybrid_output"
output_has "Stack: rust - Rust - high confidence (score 3)" \
  "rust evidence is reported" "$hybrid_output"
output_has "Stack: infra - Containers / Infrastructure - medium confidence (score 2)" \
  "weaker infrastructure evidence keeps its own confidence" "$hybrid_output"
output_lacks "Workspace: apps/web/src" \
  "nested workspace evidence is not double-counted" "$hybrid_output"
output_lacks "node_modules" "node_modules is pruned" "$hybrid_output"
output_lacks "vendor" "vendor is pruned" "$hybrid_output"
output_lacks ".venv" "virtual environments are pruned" "$hybrid_output"
output_has "no stack is selected and nothing was written" \
  "hybrid detection explicitly selects nothing" "$hybrid_output"
t_eq "$BEFORE" "$(snapshot "$HYBRID")" "hybrid detection writes no files"

# --- Paths containing spaces are handled without word splitting. ---
SPACED="$TMP_BASE/hybrid with spaces"
mkdir -p "$SPACED"
printf '{"name":"spaced"}\n' > "$SPACED/package.json"
SPACED_BEFORE="$(snapshot "$SPACED")"
t_status 0 "detection accepts a path with spaces" "$CLI" --detect "$SPACED"
spaced_output="$("$CLI" --detect "$SPACED" 2>&1)"
output_has "Layout: single (confidence: high, workspaces: 0, stacks: 1)" \
  "spaced path reports a single project" "$spaced_output"
t_eq "$SPACED_BEFORE" "$(snapshot "$SPACED")" "spaced detection writes no files"

# --- Detection never creates installer state, even for a hybrid root. ---
if find "$TMP_BASE" -name .agentic -print -quit 2>/dev/null | grep -q .; then
  t_fail "edge detection never creates installer state"
else
  t_pass "edge detection never creates installer state"
fi

t_summary
