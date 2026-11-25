#!/usr/bin/env bash
# P8 installer edge cases: pre-existing hooks, workflows, and agent files.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p8-existing.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

file_has() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF "$needle" "$file"; then t_pass "$label"; else t_fail "$label"; fi
}

file_lacks() {
  local needle="$1" file="$2" label="$3"
  if [[ -f "$file" ]] && grep -qF "$needle" "$file"; then t_fail "$label"; else t_pass "$label"; fi
}

hash_of() { ai_hash_file "$1"; }

backup_dirs() {
  find "$1/.agentic/backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '
}

init_repo() { git init -q "$1" >/dev/null 2>&1; }

# --- A Git project with its own hooks, instructions, and tool agents. ---
REPO="$TMP_BASE/existing-repo"
mkdir -p "$REPO/.github/workflows" "$REPO/.opencode/agents" \
  "$REPO/.claude/agents" "$REPO/.kilo/agents"
init_repo "$REPO"
printf '#!/usr/bin/env bash\necho user-pre-commit\n' > "$REPO/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\necho user-pre-push\n' > "$REPO/.git/hooks/pre-push"
chmod +x "$REPO/.git/hooks/pre-commit" "$REPO/.git/hooks/pre-push"
cp "$REPO/.git/hooks/pre-commit" "$TMP_BASE/orig-pre-commit"
cp "$REPO/.git/hooks/pre-push" "$TMP_BASE/orig-pre-push"
printf '# My rules\n\nUSER AGENTS CONTENT\n' > "$REPO/AGENTS.md"
printf '# My Claude notes\n\nUSER CLAUDE CONTENT\n' > "$REPO/CLAUDE.md"
printf 'name: local\nUSER WORKFLOW CONTENT\n' > "$REPO/.github/workflows/quality-gates.yml"
printf 'name: architect\nUSER OPENCODE AGENT\n' > "$REPO/.opencode/agents/architect.md"
printf 'name: reviewer\nUSER CLAUDE AGENT\n' > "$REPO/.claude/agents/reviewer.md"
printf 'name: qa-engineer\nUSER KILO AGENT\n' > "$REPO/.kilo/agents/qa-engineer.md"
WORKFLOW_HASH="$(hash_of "$REPO/.github/workflows/quality-gates.yml")"

t_status 5 "pre-existing owned agent files block a full install" "$CLI" "$REPO" --full
file_has "USER OPENCODE AGENT" "$REPO/.opencode/agents/architect.md" \
  "blocked install preserves an OpenCode agent file"
file_has "USER CLAUDE AGENT" "$REPO/.claude/agents/reviewer.md" \
  "blocked install preserves a Claude agent file"
file_has "USER KILO AGENT" "$REPO/.kilo/agents/qa-engineer.md" \
  "blocked install preserves a Kilo agent file"
t_eq "0" "$(backup_dirs "$REPO")" "blocked install creates no backup"

t_status 0 "forced full install succeeds" "$CLI" "$REPO" --full --force
file_has "USER AGENTS CONTENT" "$REPO/AGENTS.md" \
  "managed AGENTS.md keeps user content"
file_has "agentic-init:begin" "$REPO/AGENTS.md" "managed AGENTS.md block is installed"
file_has "USER CLAUDE CONTENT" "$REPO/CLAUDE.md" \
  "managed Claude adapter keeps user content"
file_has "agentic-init:begin" "$REPO/CLAUDE.md" "managed Claude block is installed"
if cmp -s "$TMP_BASE/orig-pre-commit" "$REPO/.git/hooks/pre-commit.agentic-init-user"; then
  t_pass "existing pre-commit hook is preserved byte-for-byte"
else
  t_fail "existing pre-commit hook is preserved byte-for-byte"
fi
if cmp -s "$TMP_BASE/orig-pre-push" "$REPO/.git/hooks/pre-push.agentic-init-user"; then
  t_pass "existing pre-push hook is preserved byte-for-byte"
else
  t_fail "existing pre-push hook is preserved byte-for-byte"
fi
t_eq "$WORKFLOW_HASH" "$(hash_of "$REPO/.github/workflows/quality-gates.yml")" \
  "workflow file outside the full profile is untouched"
t_output_has "hooks=2" "full install records both chained hooks" "$CLI" --status "$REPO"

t_status 0 "removal succeeds after a forced install" "$CLI" --remove "$REPO"
file_has "USER AGENTS CONTENT" "$REPO/AGENTS.md" \
  "removal keeps user content outside the managed block"
file_lacks "agentic-init:begin" "$REPO/AGENTS.md" "removal strips the managed block"
file_has "USER CLAUDE CONTENT" "$REPO/CLAUDE.md" \
  "removal keeps Claude adapter user content"
t_eq "$WORKFLOW_HASH" "$(hash_of "$REPO/.github/workflows/quality-gates.yml")" \
  "removal leaves the non-owned workflow untouched"
if cmp -s "$TMP_BASE/orig-pre-commit" "$REPO/.git/hooks/pre-commit"; then
  t_pass "removal restores the original pre-commit hook"
else
  t_fail "removal restores the original pre-commit hook"
fi
if cmp -s "$TMP_BASE/orig-pre-push" "$REPO/.git/hooks/pre-push"; then
  t_pass "removal restores the original pre-push hook"
else
  t_fail "removal restores the original pre-push hook"
fi
t_false "owned OpenCode agent file is removed" \
  test -f "$REPO/.opencode/agents/architect.md"
t_false "owned Claude agent file is removed" \
  test -f "$REPO/.claude/agents/reviewer.md"
t_false "owned Kilo agent file is removed" \
  test -f "$REPO/.kilo/agents/qa-engineer.md"

# --- Enterprise owns workflow files; a conflicting one is backed up. ---
ENT="$TMP_BASE/enterprise-workflow"
mkdir -p "$ENT/.github/workflows"
printf 'name: local\nUSER WORKFLOW CONTENT\n' > "$ENT/.github/workflows/quality-gates.yml"
t_status 5 "pre-existing workflow blocks an enterprise install" "$CLI" "$ENT" --enterprise
file_has "USER WORKFLOW CONTENT" "$ENT/.github/workflows/quality-gates.yml" \
  "blocked enterprise install preserves the workflow"
t_status 0 "forced enterprise install succeeds" "$CLI" "$ENT" --enterprise --force
if grep -qF "USER WORKFLOW CONTENT" \
    "$ENT"/.agentic/backups/*/.github/workflows/quality-gates.yml 2>/dev/null; then
  t_pass "conflicting workflow is backed up before replacement"
else
  t_fail "conflicting workflow is backed up before replacement"
fi
t_status 0 "enterprise removal succeeds" "$CLI" --remove "$ENT"
t_false "owned workflow is removed" test -f "$ENT/.github/workflows/quality-gates.yml"
if grep -qF "USER WORKFLOW CONTENT" \
    "$ENT"/.agentic/backups/*/.github/workflows/quality-gates.yml 2>/dev/null; then
  t_pass "workflow backup survives removal"
else
  t_fail "workflow backup survives removal"
fi

t_summary
