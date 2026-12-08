#!/usr/bin/env bash
# P4 behavioral gate: read-only stack evidence, confidence, and workspaces.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh
# shellcheck source=../../lib/detector.sh
source lib/detector.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-detect.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

snapshot() {
  t_snapshot_tree "$1"
}

output_has() {
  local needle="$1" label="$2" output="$3"
  if [[ "$output" == *"$needle"* ]]; then
    t_pass "$label"
  else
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

# --- Confidence mapping and signal parsing are pure read-only functions. ---
t_eq "unknown" "$(ai_detection_confidence 0)" "zero score is unknown"
t_eq "low" "$(ai_detection_confidence 1)" "score 1 is low"
t_eq "medium" "$(ai_detection_confidence 2)" "score 2 is medium"
t_eq "high" "$(ai_detection_confidence 3)" "score 3 is high"
t_eq "package.json" "$(ai_detection_signal_pattern 'package.json:3')" "signal pattern drops weight"
t_eq "3" "$(ai_detection_signal_weight 'package.json:3')" "signal weight is parsed"
t_eq "1" "$(ai_detection_signal_weight 'Makefile')" "signal weight defaults to 1"

SIGNAL_DIR="$TMP_BASE/signals"
mkdir -p "$SIGNAL_DIR"
printf '{}\n' > "$SIGNAL_DIR/sample.csproj"
printf 'hello\n' > "$SIGNAL_DIR/plain.txt"
printf '{\n  "workspaces": ["apps/*"]\n}\n' > "$SIGNAL_DIR/package.json"
t_true "basename glob matches" ai_detection_signal_matches '*.csproj:3' "$SIGNAL_DIR/sample.csproj"
t_false "basename glob rejects a different file" ai_detection_signal_matches '*.csproj:3' "$SIGNAL_DIR/plain.txt"
t_true "content hint matches" ai_detection_signal_matches 'package.json[workspaces]' "$SIGNAL_DIR/package.json"
t_false "content hint rejects a missing word" ai_detection_signal_matches 'package.json[nonexistentKey]' "$SIGNAL_DIR/package.json"

# --- Empty targets stay unknown and detection writes nothing. ---
EMPTY="$TMP_BASE/empty"
mkdir -p "$EMPTY"
EMPTY_BEFORE="$(snapshot "$EMPTY")"
t_status 0 "--detect succeeds on an empty target" "$CLI" --detect "$EMPTY"
empty_output="$("$CLI" --detect "$EMPTY" 2>&1)"
output_has "Layout: single (confidence: unknown, workspaces: 0, stacks: 0)" \
  "empty target has unknown single-project layout" "$empty_output"
output_has "No stack evidence found; facts remain TBD." "empty target keeps facts TBD" "$empty_output"
output_has "no stack is selected and nothing was written" "detection disclaims writes" "$empty_output"
t_status 0 "target may precede --detect" "$CLI" "$EMPTY" --detect
t_eq "$EMPTY_BEFORE" "$(snapshot "$EMPTY")" "empty detection leaves no files"

# --- A single-stack project reports high-confidence evidence. ---
NODE="$TMP_BASE/node-single"
mkdir -p "$NODE/docs"
printf '{"name":"demo"}\n' > "$NODE/package.json"
printf '{}\n' > "$NODE/tsconfig.json"
printf '# Demo\n' > "$NODE/README.md"
NODE_BEFORE="$(snapshot "$NODE")"
node_output="$("$CLI" --detect "$NODE" 2>&1)"
output_has "Layout: single (confidence: high, workspaces: 0, stacks: 1)" \
  "single project has high-confidence layout" "$node_output"
output_has "Stack: node - Node.js / TypeScript - high confidence" \
  "node evidence is high confidence" "$node_output"
output_has "evidence: package.json,tsconfig.json" "node evidence paths are relative" "$node_output"
output_has "no stack is selected" "single-project detection does not choose a stack" "$node_output"
t_eq "$NODE_BEFORE" "$(snapshot "$NODE")" "single-project detection leaves no files"

# --- Weak and moderate evidence keep their own confidence levels. ---
MIX="$TMP_BASE/mixed-confidence"
mkdir -p "$MIX"
printf 'FROM alpine\n' > "$MIX/Dockerfile"
printf 'all:\n\t@echo hi\n' > "$MIX/Makefile"
mix_output="$("$CLI" --detect "$MIX" 2>&1)"
output_has "Stack: infra - Containers / Infrastructure - medium confidence" \
  "Dockerfile is medium evidence" "$mix_output"
output_has "Stack: scripts - Build scripts - low confidence" \
  "Makefile is low evidence" "$mix_output"

# --- Workspace markers and nested roots produce a monorepo report. ---
MONO="$TMP_BASE/monorepo"
mkdir -p "$MONO/apps/web/src" "$MONO/services/api" "$MONO/node_modules/evil"
printf 'packages:\n  - apps/*\n  - services/*\n' > "$MONO/pnpm-workspace.yaml"
printf '{}\n' > "$MONO/apps/web/package.json"
printf '{}\n' > "$MONO/apps/web/tsconfig.json"
printf '{}\n' > "$MONO/apps/web/src/package.json"
printf '[project]\nname = "api"\n' > "$MONO/services/api/pyproject.toml"
printf '{}\n' > "$MONO/node_modules/evil/package.json"
MONO_BEFORE="$(snapshot "$MONO")"
mono_output="$("$CLI" --detect "$MONO" 2>&1)"
output_has "Layout: monorepo (confidence: high, workspaces: 2, stacks: 2)" \
  "monorepo layout and counts are reported" "$mono_output"
output_has "Workspace marker: high confidence (pnpm-workspace.yaml)" \
  "workspace marker is reported" "$mono_output"
output_has "Workspace: apps/web - high confidence" "first workspace is reported" "$mono_output"
output_has "Workspace: services/api - high confidence" "second workspace is reported" "$mono_output"
output_lacks "Workspace: apps/web/src" \
  "evidence inside a reported workspace is not double-counted" "$mono_output"
output_has "Stack: node - Node.js / TypeScript - high confidence" \
  "node workspace evidence is aggregated" "$mono_output"
output_has "Stack: python - Python - high confidence" \
  "python workspace evidence is aggregated" "$mono_output"
output_lacks "node_modules" "ignored dependency directory is not reported" "$mono_output"
t_eq "$MONO_BEFORE" "$(snapshot "$MONO")" "monorepo detection leaves no files"

# --- Multiple roots without a marker still indicate a monorepo. ---
MULTI="$TMP_BASE/multi-root"
mkdir -p "$MULTI/web" "$MULTI/api"
printf '{}\n' > "$MULTI/web/package.json"
printf 'module example.com/api\n' > "$MULTI/api/go.mod"
multi_output="$("$CLI" --detect "$MULTI" 2>&1)"
output_has "Layout: monorepo (confidence: medium, workspaces: 2, stacks: 2)" \
  "markerless multi-root layout has medium confidence" "$multi_output"
output_has "Workspace: web - high confidence" "web root is listed" "$multi_output"
output_has "Workspace: api - high confidence" "api root is listed" "$multi_output"
output_lacks "Workspace marker" "no marker is claimed for a markerless repo" "$multi_output"

# --- Content hints work and symlinked directories are never followed. ---
HINT="$TMP_BASE/content-hint"
OUTSIDE="$TMP_BASE/outside"
mkdir -p "$HINT" "$OUTSIDE"
printf '{\n  "workspaces": ["apps/*"]\n}\n' > "$HINT/package.json"
printf 'all:\n\t@echo hi\n' > "$HINT/Makefile"
printf '{}\n' > "$OUTSIDE/package.json"
ln -s "$OUTSIDE" "$HINT/linked"
mkdir -p "$HINT/linked-file"
ln -s "$OUTSIDE/package.json" "$HINT/linked-file/package.json"
hint_output="$("$CLI" --detect "$HINT" 2>&1)"
output_has "Workspace marker: high confidence (package.json)" \
  "package.json[workspaces] content hint is detected" "$hint_output"
output_has "Stack: node - Node.js / TypeScript - high confidence" \
  "content-hint fixture reports node evidence" "$hint_output"
output_lacks "Workspace: linked" "symlinked directory is not a workspace" "$hint_output"
output_lacks "linked/package.json" "symlinked target is not followed" "$hint_output"
output_lacks "Workspace: linked-file" \
  "directory with only a symlinked file is not a workspace" "$hint_output"
output_lacks "linked-file/package.json" "symlinked file is not followed" "$hint_output"

# --- Cargo workspace content hints are recognized. ---
CARGO="$TMP_BASE/cargo-workspace"
mkdir -p "$CARGO"
printf '[workspace]\nmembers = ["crates/*"]\n' > "$CARGO/Cargo.toml"
cargo_output="$("$CLI" --detect "$CARGO" 2>&1)"
output_has "Workspace marker: high confidence (Cargo.toml)" \
  "Cargo.toml[workspace] content hint is detected" "$cargo_output"
output_has "Stack: rust - Rust - high confidence" "Cargo evidence is reported" "$cargo_output"

# --- Delimiter characters in filenames cannot corrupt detection records. ---
ODD="$TMP_BASE/odd-names"
mkdir -p "$ODD"
printf '<Project />\n' > "$ODD/odd|name,1.csproj"
odd_output="$("$CLI" --detect "$ODD" 2>&1)"
output_has "Stack: dotnet - .NET - high confidence" \
  "odd filename still matches its ecosystem rule" "$odd_output"
output_has "evidence: odd%7Cname%2C1.csproj" \
  "delimiter characters are encoded in evidence" "$odd_output"
output_lacks "odd|name,1.csproj" "raw delimiters are not emitted" "$odd_output"

# --- Requested framework/datastore rules emit their own stack IDs. ---
declare -a specific_ids=(nextjs react django drf fastapi express postgres redis)
for id in ${specific_ids[@]+"${specific_ids[@]}"}; do
  dir="$TMP_BASE/specific-$id"
  mkdir -p "$dir"
  case "$id" in
    nextjs)   printf 'module.exports = {}\n' > "$dir/next.config.js" ;;
    react)    printf '{"dependencies":{"react":"18.0.0"}}\n' > "$dir/package.json" ;;
    django)   printf '#!/usr/bin/env python\n' > "$dir/manage.py"
              printf 'django==5.0\n' > "$dir/requirements.txt" ;;
    drf)      printf 'djangorestframework==3.15\n' > "$dir/requirements.txt" ;;
    fastapi)  printf 'fastapi==0.110\n' > "$dir/requirements.txt" ;;
    express)  printf '{"dependencies":{"express":"4.18.0"}}\n' > "$dir/package.json" ;;
    postgres) printf '{"dependencies":{"pg":"8.11.0"}}\n' > "$dir/package.json" ;;
    redis)    printf '{"dependencies":{"redis":"4.6.0"}}\n' > "$dir/package.json" ;;
  esac
  specific_output="$("$CLI" --detect "$dir" 2>&1)"
  case "$id" in
    nextjs)   needle='Stack: nextjs - Next.js - high confidence' ;;
    react)    needle='Stack: react - React - high confidence' ;;
    django)   needle='Stack: django - Django - high confidence' ;;
    drf)      needle='Stack: drf - Django REST Framework - high confidence' ;;
    fastapi)  needle='Stack: fastapi - FastAPI - high confidence' ;;
    express)  needle='Stack: express - Express - high confidence' ;;
    postgres) needle='Stack: postgres - PostgreSQL - medium confidence' ;;
    redis)    needle='Stack: redis - Redis - medium confidence' ;;
  esac
  output_has "$needle" "$id has an explicit detection rule" "$specific_output"
done

# --- Structural content hints reject prose false positives (AEF-010). ---
PROSE="$TMP_BASE/prose-marker"
mkdir -p "$PROSE"
printf '%s\n' '{"description":"this project uses workspaces in prose","scripts":{"test":"echo workspaces"}}' \
  > "$PROSE/package.json"
prose_output="$("$CLI" --detect "$PROSE" 2>&1)"
output_has "Layout: single" "prose mention of workspaces is not a marker" "$prose_output"
output_lacks "Workspace marker:" "prose mention does not claim a marker" "$prose_output"

PROSE_CARGO="$TMP_BASE/prose-cargo"
mkdir -p "$PROSE_CARGO"
printf '%s\n' '# [workspace] is mentioned in this comment only' > "$PROSE_CARGO/Cargo.toml"
printf '%s\n' 'description = "workspace tooling"' >> "$PROSE_CARGO/Cargo.toml"
prose_cargo_output="$("$CLI" --detect "$PROSE_CARGO" 2>&1)"
output_lacks "Workspace marker:" "commented Cargo workspace is not a marker" "$prose_cargo_output"

# --- Collocated weak evidence uses the strongest rule, not a sum (AEF-020). ---
WEAK="$TMP_BASE/weak-workspace"
mkdir -p "$WEAK/apps/x"
printf 'FROM alpine\n' > "$WEAK/apps/x/Dockerfile"
printf 'all:\n\t@echo hi\n' > "$WEAK/apps/x/Makefile"
weak_output="$("$CLI" --detect "$WEAK" 2>&1)"
output_has "Workspace: apps/x - medium confidence (score 2" \
  "workspace confidence uses the max rule score" "$weak_output"
output_lacks "Workspace: apps/x - high confidence" \
  "weak collocated workspace evidence is not overstated" "$weak_output"

# --- Symlinked targets are canonicalized for path and evidence (AEF-011). ---
REAL_NODE="$(cd -P "$NODE" && pwd)"
ln -s "$NODE" "$TMP_BASE/node-link"
link_output="$("$CLI" --detect "$TMP_BASE/node-link" 2>&1)"
output_has "Project detection for $REAL_NODE" \
  "symlinked target reports its canonical path" "$link_output"
output_lacks "Project detection for $TMP_BASE/node-link" \
  "symlinked target does not report the link path" "$link_output"
output_has "evidence: package.json,tsconfig.json" \
  "symlinked target keeps canonical relative evidence" "$link_output"

# --- Scan depth is visible and configurable, with a truncation hint (AEF-021). ---
DEEP="$TMP_BASE/deep-scan"
mkdir -p "$DEEP/a/b/c"
printf '{}\n' > "$DEEP/a/b/c/package.json"
deep_shallow="$("$CLI" --detect --detect-depth 2 "$DEEP" 2>&1)"
output_has "Workspace scan depth: 2 (truncated" \
  "shallow scan announces truncation" "$deep_shallow"
output_lacks "Workspace: a/b/c" "shallow scan omits deeper workspaces" "$deep_shallow"
deep_wide="$("$CLI" --detect --detect-depth 5 "$DEEP" 2>&1)"
output_has "Workspace: a/b/c" "explicit depth widens the workspace scan" "$deep_wide"
output_has "Workspace scan depth: 5" "explicit depth is reported" "$deep_wide"

t_status 2 "--detect-depth requires a positive integer" "$CLI" --detect-depth 0 "$DEEP"
t_status 2 "--detect-depth rejects non-numeric values" "$CLI" --detect-depth nope "$DEEP"
t_status 2 "--detect-depth is only valid with --detect" "$CLI" --check --detect-depth 2


t_status 2 "--detect --update is a usage error" "$CLI" --detect --update "$NODE"
t_status 2 "--detect --check is a usage error" "$CLI" --detect --check "$NODE"
t_status 2 "--detect --dry-run is a usage error" "$CLI" --detect --dry-run "$NODE"
t_status 4 "--detect on a missing path is a preflight failure" "$CLI" --detect "$TMP_BASE/absent"

if find "$TMP_BASE" -name .agentic -print -quit 2>/dev/null | grep -q .; then
  t_fail "detection never creates installer state"
else
  t_pass "detection never creates installer state"
fi

t_summary
