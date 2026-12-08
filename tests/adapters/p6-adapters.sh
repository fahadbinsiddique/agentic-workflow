#!/usr/bin/env bash
# P6 behavioral gate: portable agent bodies, tool adapters, safe include
# expansion, and generated agent validation. Zero external dependencies.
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
# shellcheck source=../../lib/render.sh
source lib/render.sh
# shellcheck source=../../lib/merge.sh
source lib/merge.sh
# shellcheck source=../../lib/hooks.sh
source lib/hooks.sh
# shellcheck source=../../lib/integrations.sh
source lib/integrations.sh
# shellcheck source=../../lib/detector.sh
source lib/detector.sh
# shellcheck source=../../lib/journal.sh
source lib/journal.sh
# shellcheck source=../../lib/installer.sh
source lib/installer.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p6.XXXXXX")" || exit 1
trap 'rm -rf "$TMP_BASE"' EXIT

ROLES=(architect backend-engineer devops-engineer frontend-engineer qa-engineer researcher reviewer security-auditor)

count_md() {
  find "$1" -maxdepth 1 -type f -name '*.md' 2>/dev/null | wc -l | tr -d ' '
}

# --- Portable bodies and thin adapters --------------------------------------
body_fail=0
for role in ${ROLES[@]+"${ROLES[@]}"}; do
  body="framework/agents/$role.md"
  [[ -s "$body" ]] || { t_fail "missing portable body: $role"; body_fail=$((body_fail + 1)); continue; }
  grep -qF 'AGENTS.md' "$body" || { t_fail "body does not reference canonical rules: $role"; body_fail=$((body_fail + 1)); }
  grep -qF 'read-only' "$body" || { t_fail "body is not explicitly read-only: $role"; body_fail=$((body_fail + 1)); }
  if grep -q 'agentic-init:include' "$body"; then
    t_fail "portable body contains a tool-specific marker: $role"
    body_fail=$((body_fail + 1))
  fi
done
((body_fail == 0)) && t_pass "eight portable read-only bodies are canonical"

for tool in opencode claude-code kilo-code; do
  dir="adapters/$tool/agents"
  t_eq "8" "$(count_md "$dir")" "$tool adapter count"
  for role in ${ROLES[@]+"${ROLES[@]}"}; do
    adapter="$dir/$role.md"
    [[ -s "$adapter" ]] || { t_fail "missing $tool adapter: $role"; continue; }
    [[ "$(head -n 1 "$adapter")" == "---" ]] || t_fail "$tool adapter lacks frontmatter: $role"
    grep -qF "agentic-init:include framework/agents/$role.md" "$adapter" \
      || t_fail "$tool adapter lacks body include: $role"
    if grep -qF '## 4. Non-Negotiable Rules' "$adapter"; then
      t_fail "$tool adapter duplicates canonical rules: $role"
    fi
  done
done

claude_fail=0
for role in ${ROLES[@]+"${ROLES[@]}"}; do
  file="adapters/claude-code/agents/$role.md"
  for field in 'name: ' 'description: ' 'tools: ' 'disallowedTools: ' 'permissionMode: plan'; do
    if ! head -n 12 "$file" | grep -qF "$field"; then
      t_fail "Claude adapter missing '$field': $role"
      claude_fail=$((claude_fail + 1))
    fi
  done
  [[ "$(sed -n 's/^name: //p' "$file" | head -n 1)" == "$role" ]] || {
    t_fail "Claude adapter name does not match filename: $role"
    claude_fail=$((claude_fail + 1))
  }
done
((claude_fail == 0)) && t_pass "Claude Code adapters use verified frontmatter"

kilo_fail=0
for role in ${ROLES[@]+"${ROLES[@]}"}; do
  file="adapters/kilo-code/agents/$role.md"
  for field in 'description: ' 'mode: subagent' 'permission:' '"*": deny'; do
    if ! head -n 40 "$file" | grep -qF "$field"; then
      t_fail "Kilo adapter missing '$field': $role"
      kilo_fail=$((kilo_fail + 1))
    fi
  done
done
((kilo_fail == 0)) && t_pass "Kilo Code adapters use verified frontmatter"

if grep -qF '@AGENTS.md' adapters/claude-code/CLAUDE.md; then
  t_pass "CLAUDE.md uses a native @AGENTS.md import"
else
  t_fail "CLAUDE.md does not use a native @AGENTS.md import"
fi
if grep -qF 'Read [`AGENTS.md`](AGENTS.md) first' adapters/claude-code/CLAUDE.md; then
  t_fail "CLAUDE.md still relies on prose-only AGENTS.md instructions"
else
  t_pass "CLAUDE.md does not rely on prose-only AGENTS.md instructions"
fi
if grep -qF 'Canonical project instructions' framework/core/AGENTS.md; then
  t_pass "canonical AGENTS.md still owns the engineering contract"
else
  t_fail "canonical AGENTS.md lost its contract heading"
fi

# --- Include expansion safety ------------------------------------------------
FIX="$TMP_BASE/fixture"
mkdir -p "$FIX/framework/agents" "$FIX/adapters"
printf 'You are an included body.\n' > "$FIX/framework/agents/valid.md"
printf '<!-- agentic-init:include framework/agents/valid.md -->\n' > "$FIX/adapters/valid.md"

t_true "safe include path is accepted" \
  ai_validate_include_path "$FIX" "framework/agents/valid.md"
t_false "parent traversal include is rejected" \
  ai_validate_include_path "$FIX" "../outside.md"
t_false "missing include target is rejected" \
  ai_validate_include_path "$FIX" "framework/agents/missing.md"
printf 'outside\n' > "$TMP_BASE/outside.md"
ln -s "$TMP_BASE/outside.md" "$FIX/framework/agents/link.md"
t_false "symlink include target is rejected" \
  ai_validate_include_path "$FIX" "framework/agents/link.md"
mkdir -p "$TMP_BASE/outside-parent"
printf 'outside\n' > "$TMP_BASE/outside-parent/escape.md"
ln -s "$TMP_BASE/outside-parent" "$FIX/framework/linked"
t_false "symlink parent in include path is rejected" \
  ai_validate_include_path "$FIX" "framework/linked/escape.md"
printf '<!-- agentic-init:include framework/agents/valid.md -->\n' > "$FIX/framework/agents/nested.md"
t_false "nested include target is rejected" \
  ai_validate_include_path "$FIX" "framework/agents/nested.md"

if ai_materialize "$FIX/adapters/valid.md" raw "$TMP_BASE/no-root.md" 2>/dev/null; then
  t_fail "materialize refuses include without a framework root"
else
  t_pass "materialize refuses include without a framework root"
fi

ai_render_init_context "$TMP_BASE/project" "0.1.0-dev" "2026-11-25"
t_true "raw materialize expands includes" \
  ai_materialize "$FIX/adapters/valid.md" raw "$TMP_BASE/raw.md" "$FIX"
t_true "render materialize expands includes" \
  ai_materialize "$FIX/adapters/valid.md" render "$TMP_BASE/render.md" "$FIX"
if grep -qF 'You are an included body.' "$TMP_BASE/raw.md" \
   && ! grep -q 'agentic-init:include' "$TMP_BASE/raw.md"; then
  t_pass "raw output contains the body and no marker"
else
  t_fail "raw output contains the body and no marker"
fi
if grep -qF 'You are an included body.' "$TMP_BASE/render.md" \
   && ! grep -q 'agentic-init:include' "$TMP_BASE/render.md"; then
  t_pass "rendered output contains the body and no marker"
else
  t_fail "rendered output contains the body and no marker"
fi

# --- CLI source validation rejects bad includes -----------------------------
FIX_COPY="$TMP_BASE/source-copy"
cp -R "$ROOT/." "$FIX_COPY" || exit 1
check_rejected() {
  local label="$1" output
  output="$("$FIX_COPY/bin/agentic-init" --check 2>&1)"
  if [[ $? -eq 6 && "$output" == *"invalid adapter include"* ]]; then
    t_pass "$label"
  else
    t_fail "$label (output: $output)"
  fi
}

printf '<!-- agentic-init:include ../AGENTS.md -->\n' > "$FIX_COPY/adapters/opencode/agents/invalid-unsafe.md"
check_rejected "CLI check rejects unsafe include target"
rm -f "$FIX_COPY/adapters/opencode/agents/invalid-unsafe.md"

printf '<!-- agentic-init:include framework/agents/not-here.md -->\n' > "$FIX_COPY/adapters/opencode/agents/invalid-missing.md"
check_rejected "CLI check rejects missing include target"
rm -f "$FIX_COPY/adapters/opencode/agents/invalid-missing.md"

printf '<!-- agentic-init:include framework/agents/valid.md -->\n' > "$FIX_COPY/framework/agents/valid.md"
printf '<!-- agentic-init:include framework/agents/valid.md -->\n' > "$FIX_COPY/adapters/opencode/agents/invalid-nested.md"
check_rejected "CLI check rejects nested include target"
rm -f "$FIX_COPY/adapters/opencode/agents/invalid-nested.md" "$FIX_COPY/framework/agents/valid.md"

# --- Installed adapters are generated and valid ------------------------------
FULL="$TMP_BASE/full"
mkdir -p "$FULL"
t_status 0 "full install succeeds" "$CLI" "$FULL" --full --no-hooks
for tool_dir in .opencode/agents .claude/agents .kilo/agents; do
  t_eq "8" "$(count_md "$FULL/$tool_dir")" "full install writes eight $tool_dir adapters"
done
generated_fail=0
for tool_dir in .opencode/agents .claude/agents .kilo/agents; do
  for role in ${ROLES[@]+"${ROLES[@]}"}; do
    file="$FULL/$tool_dir/$role.md"
    if ! grep -qF 'You are' "$file" || grep -q 'agentic-init:include' "$file"; then
      t_fail "generated adapter has no expanded body: $tool_dir/$role"
      generated_fail=$((generated_fail + 1))
    fi
  done
done
((generated_fail == 0)) && t_pass "all generated adapters contain expanded bodies"
if grep -qF 'agentic-init:include' "$FULL/docs/CLI_REFERENCE.md" \
   && grep -qF 'agentic-init:include' "$FULL/.opencode/README.md"; then
  t_pass "installed documentation may mention include markers in prose"
else
  t_fail "installed documentation may mention include markers in prose"
fi
t_status 0 "copied validator accepts full install" "$FULL/scripts/validate-docs.sh"
t_output_has "Summary: create=0 replace=0" "full install is idempotent" \
  "$CLI" "$FULL" --full --dry-run --no-hooks

printf '\n<!-- agentic-init:include framework/agents/architect.md -->\n' \
  >> "$FULL/.claude/agents/architect.md"
validator_output="$("$FULL/scripts/validate-docs.sh" 2>&1)"
if grep -q 'unresolved include markers' <<< "$validator_output"; then
  t_pass "copied validator rejects unresolved installed markers"
else
  t_fail "copied validator rejects unresolved installed markers (output: $validator_output)"
fi

ENTERPRISE="$TMP_BASE/enterprise"
mkdir -p "$ENTERPRISE"
t_status 0 "enterprise install succeeds" "$CLI" "$ENTERPRISE" --enterprise --no-hooks
for tool_dir in .opencode/agents .claude/agents .kilo/agents; do
  t_eq "8" "$(count_md "$ENTERPRISE/$tool_dir")" "enterprise install writes eight $tool_dir adapters"
done
t_status 0 "copied validator accepts enterprise install" "$ENTERPRISE/scripts/validate-docs.sh"

CORE="$TMP_BASE/core"
mkdir -p "$CORE"
t_status 0 "core install still succeeds" "$CLI" "$CORE" --no-hooks
for tool_dir in .claude/agents .kilo/agents .opencode/agents; do
  [[ ! -d "$CORE/$tool_dir" ]] && t_pass "core install omits $tool_dir" \
    || t_fail "core install unexpectedly created $tool_dir"
done
t_eq "8" "$(count_md "$CORE/framework/agents")" "core install keeps portable bodies"

# --- Installed detector is a thin wrapper over agentic-init (AEF-012) -------
WRAPPER="$CORE/scripts/detect-stack.sh"
if grep -qF -- '--detect' "$WRAPPER" && grep -qF 'agentic-init' "$WRAPPER"; then
  t_pass "installed detect-stack.sh delegates to agentic-init --detect"
else
  t_fail "installed detect-stack.sh does not delegate to agentic-init --detect"
fi
if grep -Eq 'package\.json|pyproject\.toml|Cargo\.toml|go\.mod|composer\.json' "$WRAPPER"; then
  t_fail "installed detect-stack.sh still hardcodes stack signals"
else
  t_pass "installed detect-stack.sh contains no hardcoded stack signals"
fi

printf '{"name":"wrapper-demo"}\n' > "$CORE/package.json"
printf 'FROM alpine\n' > "$CORE/Dockerfile"
wrapper_output="$(AGENTIC_INIT="$CLI" "$WRAPPER" 2>&1)"
wrapper_rc=$?
cli_output="$("$CLI" --detect "$CORE" 2>&1)"
t_eq "0" "$wrapper_rc" "wrapper succeeds when agentic-init is available"
t_eq "$cli_output" "$wrapper_output" "wrapper and CLI report identical detection results"

t_status 127 "wrapper fails clearly when agentic-init is absent" \
  env AGENTIC_INIT="$TMP_BASE/no-such-agentic-init" "$WRAPPER"
missing_output="$(env AGENTIC_INIT="$TMP_BASE/no-such-agentic-init" "$WRAPPER" 2>&1)"
if [[ "$missing_output" == *"not on PATH"* ]]; then
  t_pass "wrapper names the missing CLI"
else
  t_fail "wrapper names the missing CLI (output: $missing_output)"
fi
if [[ "$missing_output" == *"no detection rules of its own"* ]]; then
  t_pass "wrapper fallback disclaims divergent detection rules"
else
  t_fail "wrapper fallback disclaims divergent detection rules"
fi

# --- Hook documentation points at the real Git hook directory (AEF-014) -----
for file in adapters/claude-code/CLAUDE.md framework/docs/AGENT_WORKFLOW.md \
            framework/templates/agent-runtime-README.md; do
  if [[ ! -f "$file" ]]; then
    t_fail "hook-path documentation missing: $file"
  elif grep -qF '.agent/hooks' "$file"; then
    t_fail "stale .agent/hooks reference remains: $file"
  else
    t_pass "no stale .agent/hooks reference: $file"
  fi
done
for file in "$FULL/docs/AGENT_WORKFLOW.md" "$FULL/.agent/templates/agent-runtime-README.md"; do
  if [[ ! -f "$file" ]]; then
    t_fail "installed documentation missing: $file"
  elif grep -qF '.agent/hooks' "$file"; then
    t_fail "installed documentation still points at .agent/hooks: $file"
  else
    t_pass "installed documentation uses the Git hook path: $file"
  fi
done
if grep -qF 'rev-parse --git-path hooks' "$FULL/docs/AGENT_WORKFLOW.md"; then
  t_pass "installed workflow documents the resolved Git hook directory"
else
  t_fail "installed workflow does not document the resolved Git hook directory"
fi

t_summary
