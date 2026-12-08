#!/usr/bin/env bash
# P4 structural gate: detection registry, library, CLI wiring, and tests.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"

required=(
  config/detection.json
  lib/detector.sh
  tests/detector/p4-structure.sh
  tests/detector/p4-detect.sh
  framework/docs/CLI_REFERENCE.md
)
missing=0
for file in ${required[@]+"${required[@]}"}; do
  if [[ ! -s "$file" ]]; then
    t_fail "missing or empty: $file"
    missing=$((missing + 1))
  fi
done
((missing == 0)) && t_pass "P4 files present (${#required[@]})"

if grep -q '"schema": "1"' config/detection.json; then
  t_pass "detection registry declares schema 1"
else
  t_fail "detection registry declares schema 1"
fi

rule_count="$(grep -c '{"rule":"' config/detection.json)"
if ((rule_count > 0)); then
  t_pass "detection registry has $rule_count rules"
else
  t_fail "detection registry has no rules"
fi

marker_count="$(grep -c '{"marker":"' config/detection.json)"
if ((marker_count > 0)); then
  t_pass "detection registry has $marker_count workspace marker"
else
  t_fail "detection registry has no workspace marker"
fi

for needle in 'package.json' 'Cargo.toml[workspace]' 'pnpm-workspace.yaml'; do
  if grep -qF "$needle" config/detection.json; then
    t_pass "detection registry covers $needle"
  else
    t_fail "detection registry covers $needle"
  fi
done

if grep -q 'lib/detector.sh' lib/validator.sh; then
  t_pass "framework validation requires the detector library"
else
  t_fail "framework validation requires the detector library"
fi

if ! bash -n lib/detector.sh; then
  t_fail "detector library has valid Bash syntax"
else
  t_pass "detector library has valid Bash syntax"
fi

t_status 0 "CLI integrity check passes with the detection registry" "$CLI" --check
t_output_has "config/detection.json" "check reports the detection registry" "$CLI" --check
t_output_has "--detect" "help documents detection" "$CLI" --help

# --- --check rejects a registry that cannot detect anything. ---
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p4-structure.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

empty_registry_tree() {
  local dir="$1" content="$2"
  mkdir -p "$dir"
  cp -R "$ROOT/." "$dir/"
  printf '%s\n' "$content" > "$dir/config/detection.json"
}

NO_RULES="$TMP_BASE/no-rules"
empty_registry_tree "$NO_RULES" \
  '{"schema":"1","rules":[],"workspace_markers":[{"marker":"workspace|Workspace / monorepo marker|pnpm-workspace.yaml:3|Root-level workspace declarations"}]}'
t_status 6 "--check rejects a registry with no rules" "$NO_RULES/bin/agentic-init" --check
t_output_has "no detection rules" "empty rule set is named" "$NO_RULES/bin/agentic-init" --check

NO_MARKERS="$TMP_BASE/no-markers"
empty_registry_tree "$NO_MARKERS" \
  '{"schema":"1","rules":[{"rule":"node|Node.js / TypeScript|package.json:3|JavaScript and TypeScript runtimes"}],"workspace_markers":[]}'
t_status 6 "--check rejects a registry with no workspace markers" "$NO_MARKERS/bin/agentic-init" --check
t_output_has "no workspace markers" "empty marker set is named" "$NO_MARKERS/bin/agentic-init" --check

t_summary
