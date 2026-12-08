#!/usr/bin/env bash
# P1 structural gate. Zero external dependencies: Bash + coreutils only.
# Verifies that the framework source skeleton is complete and that no
# bootstrap-project identity leaked into installation assets.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

pass_count=0
fail_count=0

pass() { printf '[PASS] %s\n' "$*"; pass_count=$((pass_count + 1)); }
fail() { printf '[FAIL] %s\n' "$*" >&2; fail_count=$((fail_count + 1)); }

required_dirs=(
  bin lib config
  framework/core framework/docs framework/agents framework/skills
  framework/scripts framework/hooks framework/templates
  framework/templates/workflows framework/templates/github
  adapters/claude-code adapters/opencode adapters/opencode/agents adapters/kilo-code
  profiles/core profiles/full profiles/minimal profiles/enterprise
  tests/installer tests/detector tests/merger tests/updater tests/fixtures tests/structure
  docs/archive .github/workflows
)
missing=0
for dir in ${required_dirs[@]+"${required_dirs[@]}"}; do
  [[ -d "$dir" ]] || { fail "missing directory: $dir"; missing=$((missing + 1)); }
done
((missing == 0)) && pass "directories present (${#required_dirs[@]})"

# Empty directories are not tracked by Git. These placeholders keep the gate
# reproducible after a clone. docs/archive and .github/workflows are kept as
# empty placeholders after bootstrap history was excluded from the public release.
placeholder_dirs=(
  bin lib config adapters/kilo-code
  profiles/core profiles/full profiles/minimal profiles/enterprise
  tests/installer tests/detector tests/merger tests/updater tests/fixtures
  docs/archive .github/workflows
)
placeholder_fail=0
for dir in ${placeholder_dirs[@]+"${placeholder_dirs[@]}"}; do
  [[ -f "$dir/.gitkeep" ]] || {
    fail "missing placeholder: $dir/.gitkeep"
    placeholder_fail=$((placeholder_fail + 1))
  }
done
((placeholder_fail == 0)) && pass "placeholders present (${#placeholder_dirs[@]})"

required_files=(
  README.md VERSION
  framework/core/AGENTS.md
  framework/core/.editorconfig framework/core/.gitignore
  framework/docs/AGENT_WORKFLOW.md framework/docs/PROMPTS.md framework/docs/TASKS.md
  framework/docs/ADR.md framework/docs/README.md framework/docs/CHANGELOG.md
  framework/docs/KNOWN_ISSUES.md framework/docs/GLOSSARY.md
  framework/templates/TASKS.md framework/templates/target-README.md
  framework/templates/project-profile.md framework/templates/quality.conf
  framework/templates/HANDOFF.md framework/templates/global-AGENTS.md
  framework/scripts/validate-docs.sh framework/scripts/quality-gate.sh
  framework/scripts/new-session.sh framework/scripts/detect-stack.sh
  framework/scripts/install-hooks.sh
  framework/hooks/pre-commit framework/hooks/pre-push
  adapters/claude-code/CLAUDE.md adapters/opencode/opencode.json
  adapters/opencode/README.md
  # Bootstrap history is excluded from the public release; only the
  # docs/archive/.gitkeep placeholder remains (checked above).
  tests/structure/p1-structure.sh
)
# The CLAUDE.md adapter intentionally lives under adapters/, not framework/core/.
missing=0
for file in ${required_files[@]+"${required_files[@]}"}; do
  [[ -s "$file" ]] || { fail "missing or empty file: $file"; missing=$((missing + 1)); }
done
((missing == 0)) && pass "required files present"

agent_count="$(find framework/agents -maxdepth 1 -name '*.md' -type f | wc -l | tr -d ' ')"
adapter_count="$(find adapters/opencode/agents -maxdepth 1 -name '*.md' -type f | wc -l | tr -d ' ')"
[[ "$agent_count" == "8" ]] && pass "agent bodies: 8" || fail "agent bodies: expected 8, got $agent_count"
[[ "$adapter_count" == "8" ]] && pass "OpenCode adapters: 8" || fail "OpenCode adapters: expected 8, got $adapter_count"

include_fail=0
for adapter in adapters/opencode/agents/*.md; do
  role="$(basename "$adapter" .md)"
  grep -qF "agentic-init:include framework/agents/$role.md" "$adapter" || {
    fail "adapter missing include marker: $adapter"
    include_fail=$((include_fail + 1))
  }
  head -n 1 "$adapter" | grep -q '^---$' || {
    fail "adapter missing frontmatter: $adapter"
    include_fail=$((include_fail + 1))
  }
done
((include_fail == 0)) && pass "agent adapters reference their universal bodies"

skill_count="$(find framework/skills -mindepth 2 -maxdepth 2 -name SKILL.md -type f | wc -l | tr -d ' ')"
[[ "$skill_count" == "9" ]] && pass "skills: 9" || fail "skills: expected 9, got $skill_count"

skill_name_fail=0
while IFS= read -r skill_file; do
  skill_id="$(basename "$(dirname "$skill_file")")"
  skill_name="$(sed -n 's/^name:[[:space:]]*//p' "$skill_file" | head -n 1)"
  if [[ ! "$skill_name" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
    fail "source skill name is not lowercase kebab-case: $skill_file ($skill_name)"
    skill_name_fail=$((skill_name_fail + 1))
  elif [[ "$skill_name" != "$skill_id" ]]; then
    fail "source skill name does not match directory: $skill_file ($skill_name != $skill_id)"
    skill_name_fail=$((skill_name_fail + 1))
  fi
done < <(find framework/skills -mindepth 2 -maxdepth 2 -name SKILL.md -type f | LC_ALL=C sort)
((skill_name_fail == 0)) && pass "source skill names match their kebab-case directory ids"

version="$(tr -d '[:space:]' < VERSION)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]+)?$ ]] && pass "VERSION: $version" || fail "invalid VERSION: $version"

# Full-repo check (excluding history and this script) for project identity,
# bootstrap task IDs, bootstrap ADRs, and the bootstrap date.
leak_pattern='(^|[^A-Za-z])(dcuQhub|SETUP-[0-9]{3}|META-[0-9]{3}|FRM-[0-9]{3}|ADR-000[1-4]|2026-11-24)'
leak=""
while IFS= read -r -d '' file; do
  grep -q -E "$leak_pattern" "$file" 2>/dev/null && leak="${leak}${file}"$'\n'
done < <(find . -path './.git' -prune -o -path './docs/archive' -prune \
  -o -name 'p1-structure.sh' -prune -o -type f -print0 2>/dev/null)
leak="${leak%$'\n'}"
[[ -z "$leak" ]] && pass "no bootstrap identity in installation assets" || fail "bootstrap identity leaked: $leak"

# Bash 4-only constructs and unguarded GNU-only utility flags would break the
# documented portability boundary. Keep production scripts strict.
portable_pattern='declare[[:space:]]+-A|mapfile|readarray|coproc|\$\{[A-Za-z_][A-Za-z0-9_]*,,|\$\{[A-Za-z_][A-Za-z0-9_]*\^\^|local[[:space:]]+-n'
gnu_pattern='grep[^|]*--(exclude|include|perl-regexp)|sed[[:space:]]+-i|readlink[[:space:]]+-f|sort[[:space:]]+-V|date[[:space:]]+-d'
array_pattern='(^|[^+])"\$\{[A-Za-z_][A-Za-z0-9_]*\[@\]\}"'
portable_fail=0
while IFS= read -r -d '' file; do
  if grep -qE "$portable_pattern" "$file" 2>/dev/null; then
    fail "Bash 4-only construct in $file"
    portable_fail=$((portable_fail + 1))
  fi
  if grep -qE "$gnu_pattern" "$file" 2>/dev/null; then
    fail "unguarded GNU-only utility flag in $file"
    portable_fail=$((portable_fail + 1))
  fi
  if grep -qE "$array_pattern" "$file" 2>/dev/null; then
    fail "unguarded empty-array expansion in $file"
    portable_fail=$((portable_fail + 1))
  fi
done < <(find bin lib framework/scripts framework/hooks -type f \
  \( -name '*.sh' -o -name 'agentic-init' -o -name 'pre-commit' -o -name 'pre-push' \) -print0)
((portable_fail == 0)) && pass "production scripts avoid Bash 4 and unguarded GNU-only constructs"

syntax_fail=0
while IFS= read -r -d '' file; do
  bash -n "$file" 2>/dev/null || { fail "shell syntax: $file"; syntax_fail=$((syntax_fail + 1)); }
done < <(find framework/scripts framework/hooks tests -type f \( -name '*.sh' -o -name 'pre-commit' -o -name 'pre-push' \) -print0)
((syntax_fail == 0)) && pass "shell syntax valid"

if command -v python3 >/dev/null 2>&1; then
  python3 -c 'import json,sys; json.load(open(sys.argv[1]))' adapters/opencode/opencode.json \
    && pass "opencode.json valid JSON" || fail "opencode.json invalid JSON"
else
  printf '[WARN] python3 unavailable; JSON check skipped\n'
fi

printf '\nPassed: %d\nFailed: %d\n' "$pass_count" "$fail_count"
((fail_count == 0)) || exit 1
exit 0
