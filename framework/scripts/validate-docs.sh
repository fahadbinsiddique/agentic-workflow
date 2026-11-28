#!/usr/bin/env bash
# Validate an installed framework tree using its own installation manifest.
# Read-only: this script must not modify project files. It validates exactly
# the files recorded in .agentic/manifest.json, so minimal, core, full, and
# enterprise installs all use the same contract without adapter assumptions.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

pass_count=0
warn_count=0
fail_count=0

pass() { printf '[PASS] %s\n' "$*"; pass_count=$((pass_count + 1)); }
warn() { printf '[WARN] %s\n' "$*"; warn_count=$((warn_count + 1)); }
fail() { printf '[FAIL] %s\n' "$*" >&2; fail_count=$((fail_count + 1)); }
info() { printf '[INFO] %s\n' "$*"; }
section() { printf '\n== %s ==\n' "$*"; }

summary() {
  section "Summary"
  printf 'Passed: %d\n' "$pass_count"
  printf 'Warnings: %d\n' "$warn_count"
  printf 'Failures: %d\n' "$fail_count"
  ((fail_count == 0))
}

MANIFEST="$ROOT/.agentic/manifest.json"
section "Installed manifest"

if [[ ! -s "$MANIFEST" ]]; then
  fail "installation manifest missing or empty: .agentic/manifest.json"
  info "Run 'agentic-init .' before validating an installed framework."
  summary || exit 1
fi
if ! grep -q '"schema": "1"' "$MANIFEST"; then
  fail "installation manifest has an unsupported schema"
fi
if [[ "$(tail -n 1 "$MANIFEST")" != "}" ]]; then
  fail "installation manifest is truncated"
fi

PROFILE="$(sed -n 's/.*"profile": "\([^"]*\)".*/\1/p' "$MANIFEST" | head -n 1)"
if [[ -z "$PROFILE" ]]; then
  fail "installation manifest does not record a profile"
else
  info "installed profile: $PROFILE"
fi

RECORDS="$(sed -n 's/.*{"file":"\([^"]*\)".*/\1/p' "$MANIFEST")"
PATHS="$(printf '%s\n' "$RECORDS" | cut -d'|' -f1 | sed '/^$/d')"
if [[ -z "$PATHS" ]]; then
  fail "installation manifest records no files"
  summary || exit 1
fi
FILE_COUNT="$(printf '%s\n' "$PATHS" | wc -l | tr -d ' ')"
info "installed files: $FILE_COUNT"

has_file() {
  grep -qFx -- "$1" <<< "$PATHS"
}

matching_paths() {
  printf '%s\n' "$PATHS" | grep -E "$1" || true
}

# ---------------------------------------------------------------------------
# 1. Every file recorded by the installer must still exist and be readable.
# ---------------------------------------------------------------------------
section "Installed files"

file_fail=0
while IFS= read -r file; do
  [[ -n "$file" ]] || continue
  case "$file" in
    /*|*..*)
      fail "unsafe installed path: $file"
      file_fail=$((file_fail + 1))
      continue
      ;;
  esac
  if [[ -L "$ROOT/$file" ]]; then
    fail "installed path was replaced by a symlink: $file"
    file_fail=$((file_fail + 1))
  elif [[ ! -s "$ROOT/$file" ]]; then
    fail "installed file missing or empty: $file"
    file_fail=$((file_fail + 1))
  fi
done <<< "$PATHS"
if ((file_fail == 0)); then
  pass "installed files present and readable ($FILE_COUNT)"
fi

# ---------------------------------------------------------------------------
# 2. Canonical references are checked only when their files were installed.
# ---------------------------------------------------------------------------
section "Canonical references"

ref_fail=0
if has_file "AGENTS.md"; then
  for ref in "docs/AGENT_WORKFLOW.md" "docs/PROJECT_PROFILE.md" "docs/TASKS.md" ".agent/sessions/HANDOFF.md"; do
    if ! grep -qF "$ref" AGENTS.md; then
      fail "AGENTS.md does not reference $ref"
      ref_fail=$((ref_fail + 1))
    fi
  done
  if has_file "CLAUDE.md" && ! grep -qF "@AGENTS.md" CLAUDE.md; then
    fail "CLAUDE.md does not import AGENTS.md with @AGENTS.md"
    ref_fail=$((ref_fail + 1))
  fi
  if ((ref_fail == 0)); then
    pass "canonical references present"
  fi
else
  info "AGENTS.md is not installed in this profile; reference check skipped"
fi

# ---------------------------------------------------------------------------
# 3. Installed skills only. Absent skills are not an error in smaller profiles.
# ---------------------------------------------------------------------------
section "Skills"

skill_paths="$(matching_paths '^\.agents/skills/[^/]+/SKILL\.md$')"
skill_fail=0
skill_count=0
if [[ -n "$skill_paths" ]]; then
  while IFS= read -r skill_file; do
    [[ -n "$skill_file" ]] || continue
    skill_count=$((skill_count + 1))
    skill_id="$(basename "$(dirname "$skill_file")")"
    if [[ "$(head -n 1 "$ROOT/$skill_file" 2>/dev/null)" != "---" ]]; then
      fail "skill frontmatter missing opening delimiter: $skill_file"
      skill_fail=$((skill_fail + 1))
    fi
    skill_name="$(head -n 12 "$ROOT/$skill_file" 2>/dev/null | sed -n 's/^name:[[:space:]]*//p' | head -n 1)"
    if [[ -z "$skill_name" ]]; then
      fail "skill frontmatter missing name: $skill_file"
      skill_fail=$((skill_fail + 1))
    elif [[ ! "$skill_name" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      fail "skill name must be lowercase kebab-case: $skill_file ($skill_name)"
      skill_fail=$((skill_fail + 1))
    elif [[ ${#skill_name} -gt 64 ]]; then
      fail "skill name exceeds 64 characters: $skill_file"
      skill_fail=$((skill_fail + 1))
    elif [[ "$skill_name" != "$skill_id" ]]; then
      fail "skill name must match its directory: $skill_file ($skill_name != $skill_id)"
      skill_fail=$((skill_fail + 1))
    fi
    if ! head -n 12 "$ROOT/$skill_file" 2>/dev/null | grep -q '^description: '; then
      fail "skill frontmatter missing description: $skill_file"
      skill_fail=$((skill_fail + 1))
    fi
    if [[ ! "$skill_id" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      fail "unexpected skill directory name: $skill_id"
      skill_fail=$((skill_fail + 1))
    fi
  done <<< "$skill_paths"
  if ((skill_fail == 0)); then
    pass "installed skills present and frontmatter valid ($skill_count)"
  fi
else
  info "no skills installed in this profile; skill check skipped"
fi

# ---------------------------------------------------------------------------
# 4. Installed OpenCode agent bodies only.
# ---------------------------------------------------------------------------
section "OpenCode agents"

agent_paths="$(matching_paths '^\.opencode/agents/.+\.md$')"
agent_fail=0
agent_count=0
if [[ -n "$agent_paths" ]]; then
  while IFS= read -r agent_file; do
    [[ -n "$agent_file" ]] || continue
    agent_count=$((agent_count + 1))
    if [[ "$(basename "$agent_file")" == "README.md" ]]; then
      fail "README.md inside .opencode/agents is treated as an agent: $agent_file"
      agent_fail=$((agent_fail + 1))
      continue
    fi
    if [[ "$(head -n 1 "$ROOT/$agent_file" 2>/dev/null)" != "---" ]]; then
      fail "agent frontmatter missing opening delimiter: $agent_file"
      agent_fail=$((agent_fail + 1))
    fi
    if ! head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^description: '; then
      fail "agent frontmatter missing description: $agent_file"
      agent_fail=$((agent_fail + 1))
    fi
    if ! head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^mode: subagent$'; then
      fail "agent must use mode: subagent: $agent_file"
      agent_fail=$((agent_fail + 1))
    fi
  done <<< "$agent_paths"
  if ((agent_fail == 0)); then
    pass "installed OpenCode agents valid ($agent_count)"
  fi
else
  info "no OpenCode agents installed in this profile; agent check skipped"
fi

# ---------------------------------------------------------------------------
# 4b. Claude Code and Kilo Code adapters, only when installed.
# ---------------------------------------------------------------------------
section "Claude Code and Kilo Code agents"

claude_paths="$(matching_paths '^\.claude/agents/.+\.md$')"
kilo_paths="$(matching_paths '^\.kilo/agents/.+\.md$')"
adapter_fail=0
adapter_count=0

if [[ -n "$claude_paths" ]]; then
  while IFS= read -r agent_file; do
    [[ -n "$agent_file" ]] || continue
    adapter_count=$((adapter_count + 1))
    head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^name: ' || {
      fail "Claude agent missing name: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
    head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^description: ' || {
      fail "Claude agent missing description: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
    head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^permissionMode: plan$' || {
      fail "Claude agent must use permissionMode: plan: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
  done <<< "$claude_paths"
else
  info "no Claude Code agents installed in this profile; check skipped"
fi

if [[ -n "$kilo_paths" ]]; then
  while IFS= read -r agent_file; do
    [[ -n "$agent_file" ]] || continue
    adapter_count=$((adapter_count + 1))
    head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^description: ' || {
      fail "Kilo agent missing description: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
    head -n 12 "$ROOT/$agent_file" 2>/dev/null | grep -q '^mode: subagent$' || {
      fail "Kilo agent must use mode: subagent: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
    head -n 40 "$ROOT/$agent_file" 2>/dev/null | grep -q '^permission:$' || {
      fail "Kilo agent missing permission block: $agent_file"; adapter_fail=$((adapter_fail + 1));
    }
  done <<< "$kilo_paths"
else
  info "no Kilo Code agents installed in this profile; check skipped"
fi

unresolved="$(printf '%s\n' "$PATHS" | while IFS= read -r file; do
  [[ "$file" == *.md ]] || continue
  grep -lE '^<!--[[:space:]]+agentic-init:include[[:space:]]+[^[:space:]]+[[:space:]]+-->$' \
    "$ROOT/$file" 2>/dev/null || true
done)"
if [[ -n "$unresolved" ]]; then
  fail "unresolved include markers in installed files: $unresolved"
  adapter_fail=$((adapter_fail + 1))
fi

if ((adapter_fail == 0)); then
  pass "tool adapters valid with no unresolved includes ($adapter_count)"
fi

# ---------------------------------------------------------------------------
# 5. Task schema, only when the task ledger was installed.
# ---------------------------------------------------------------------------
if has_file "docs/TASKS.md"; then
  section "Task schema"

  task_output="$(awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    function getfield(blocktext, label,    n, i, lines, line, prefix) {
      prefix = "- **" label ":**"
      n = split(blocktext, lines, "\n")
      for (i = 1; i <= n; i++) {
        line = trim(lines[i])
        if (index(line, prefix) == 1) return trim(substr(line, length(prefix) + 1))
      }
      return ""
    }
    function check_task(    req, nreq, i, r, missing, status, evidence, deps, nd, parts, j, dep) {
      if (id == "") return
      missing = ""
      nreq = split("Status|Priority|Phase|Owner|Dependencies|Affected modules|Implementation|Acceptance criteria|Verification|Evidence|Risks / notes", req, "[|]")
      for (i = 1; i <= nreq; i++) {
        r = req[i]
        if (index(block, "- **" r ":**") == 0) missing = missing " " r
      }
      if (missing != "") print "task " id " missing:" missing
      if (id in seen) print "duplicate task id: " id
      seen[id] = 1

      status = getfield(block, "Status")
      task_status[id] = status
      normalized = status
      gsub(/ /, "_", normalized)
      allowed = " BACKLOG READY IN_PROGRESS IN_REVIEW VERIFIED BLOCKED "
      if (status == "" || index(allowed, " " normalized " ") == 0) {
        print "task " id " has invalid status: " status
      }

      evidence = getfield(block, "Evidence")
      if (status == "VERIFIED" && (evidence == "" || evidence ~ /^TBD/)) {
        print "task " id " is VERIFIED but has no recorded evidence"
      }

      deps = getfield(block, "Dependencies")
      if (deps != "" && deps != "None" && deps != "TBD") {
        nd = split(deps, parts, ",")
        for (j = 1; j <= nd; j++) {
          dep = trim(parts[j])
          if (dep == "" || dep == "None" || dep == "TBD") continue
          dep_list[id] = dep_list[id] " " dep
        }
      }
    }
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    /^## 8[.] Backlog Summary/ { insummary = 1; next }
    /^## / {
      if (insummary) insummary = 0
      if (inblock) { check_task(); inblock = 0; id = "" }
      next
    }
    insummary && /^[|]/ {
      n = split($0, fields, "[|]")
      if (n >= 4) {
        sid = trim(fields[2])
        sst = trim(fields[4])
        if (sid ~ /^[A-Z]+-[0-9][0-9][0-9]$/) summary_status[sid] = sst
      }
      next
    }
    /^### [A-Z][A-Z0-9]*-[0-9][0-9][0-9] / {
      check_task()
      id = $2
      block = $0
      inblock = 1
      next
    }
    { if (inblock) block = block "\n" $0 }
    END {
      if (inblock) check_task()
      for (t in dep_list) {
        nd = split(dep_list[t], parts, " ")
        for (i = 1; i <= nd; i++) {
          if (parts[i] != "" && !(parts[i] in seen)) {
            print "task " t " depends on unknown task " parts[i]
          }
        }
      }
      for (s in summary_status) {
        if (!(s in task_status)) {
          print "backlog summary lists " s " but no task entry exists"
        } else if (summary_status[s] != task_status[s]) {
          print "task " s " status mismatch: summary=" summary_status[s] " detail=" task_status[s]
        }
      }
    }
  ' docs/TASKS.md)"

  if [[ -n "$task_output" ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] && fail "TASKS.md: $line"
    done <<< "$task_output"
  else
    pass "TASKS.md task schema and statuses valid"
  fi
else
  section "Task schema"
  info "docs/TASKS.md is not installed in this profile; schema check skipped"
fi

# ---------------------------------------------------------------------------
# 6. Markdown links among installed documentation only.
# ---------------------------------------------------------------------------
section "Markdown links"

md_paths="$(matching_paths '\.md$')"
broken_links=0
skipped_links=0
while IFS= read -r rel_md; do
  [[ -n "$rel_md" ]] || continue
  md_file="$ROOT/$rel_md"
  md_dir="$(dirname "$md_file")"
  line_no=0
  in_fence=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    if [[ "$line" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then
      if ((in_fence == 0)); then in_fence=1; else in_fence=0; fi
      continue
    fi
    ((in_fence == 1)) && continue

    while IFS= read -r match; do
      [[ -n "$match" ]] || continue
      target="${match#*](}"
      target="${target%)}"
      target="${target%%#*}"
      target="${target%%\?*}"
      [[ -n "$target" ]] || continue
      case "$target" in
        http://*|https://*|mailto:*|tel:*|/*|'#'*) continue ;;
      esac
      [[ "$target" == *".md" ]] || continue
      if [[ "$target" == *"{"* || "$target" == *"}"* || "$target" == *"<"* || "$target" == *">"* || "$target" == *"%"* ]]; then
        continue
      fi
      if [[ ! -e "$md_dir/$target" ]]; then
        # Links to destinations that this profile did not install are outside
        # the validation scope; report them without failing the smaller profile.
        md_dir_rel="$(dirname "$rel_md")"
        [[ "$md_dir_rel" == "." ]] && target_rel="$target" || target_rel="$md_dir_rel/$target"
        if has_file "$target_rel"; then
          fail "broken link: $rel_md:$line_no -> $target"
          broken_links=$((broken_links + 1))
        else
          skipped_links=$((skipped_links + 1))
        fi
      fi
    done < <(printf '%s\n' "$line" | grep -oE '\[[^]]*\]\([^)]+\.md[^)]*\)' || true)
  done < "$md_file"
done <<< "$md_paths"

if ((broken_links == 0)); then
  pass "installed markdown links resolve"
fi
if ((skipped_links > 0)); then
  info "links to uninstalled profile destinations skipped: $skipped_links"
fi

# ---------------------------------------------------------------------------
# 7. Shell syntax and executable bits for installed scripts only.
# ---------------------------------------------------------------------------
section "Shell scripts"

shell_paths="$(matching_paths '\.sh$')"
syntax_fail=0
shell_count=0
if [[ -n "$shell_paths" ]]; then
  while IFS= read -r shell_file; do
    [[ -n "$shell_file" ]] || continue
    shell_count=$((shell_count + 1))
    if ! bash -n "$ROOT/$shell_file" 2>/dev/null; then
      fail "shell syntax error: $shell_file"
      syntax_fail=$((syntax_fail + 1))
    fi
    if [[ ! -x "$ROOT/$shell_file" ]]; then
      warn "script is not executable: $shell_file"
    fi
  done <<< "$shell_paths"
  if ((syntax_fail == 0)); then
    pass "installed shell syntax valid ($shell_count files)"
  fi
else
  info "no shell scripts installed in this profile; syntax check skipped"
fi

# ---------------------------------------------------------------------------
# 8. JSON and YAML configuration, only when installed.
# ---------------------------------------------------------------------------
section "Configuration files"

if has_file "opencode.json"; then
  if command -v python3 >/dev/null 2>&1; then
    if python3 -c 'import json,sys; json.load(open(sys.argv[1]))' opencode.json; then
      pass "opencode.json is valid JSON"
    else
      fail "opencode.json is not valid JSON"
    fi
  elif command -v node >/dev/null 2>&1; then
    if node -e 'JSON.parse(require("fs").readFileSync("opencode.json", "utf8"))'; then
      pass "opencode.json is valid JSON"
    else
      fail "opencode.json is not valid JSON"
    fi
  else
    warn "no python3 or node available; skipped JSON validation"
  fi
else
  info "opencode.json is not installed in this profile; JSON check skipped"
fi

yaml_paths="$(matching_paths '^\.github/.+\.ya?ml$')"
if [[ -n "$yaml_paths" ]]; then
  if command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1; then
    yaml_fail=0
    yaml_count=0
    while IFS= read -r yaml_file; do
      [[ -n "$yaml_file" ]] || continue
      yaml_count=$((yaml_count + 1))
      if ! python3 -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1]))' "$ROOT/$yaml_file" 2>/dev/null; then
        fail "invalid YAML: $yaml_file"
        yaml_fail=$((yaml_fail + 1))
      fi
    done <<< "$yaml_paths"
    if ((yaml_fail == 0)); then
      pass "installed GitHub YAML files are valid ($yaml_count files)"
    fi
  else
    warn "PyYAML unavailable; skipped YAML validation"
  fi
else
  info "no GitHub YAML files installed in this profile; YAML check skipped"
fi

# ---------------------------------------------------------------------------
# 9. Documentation completeness signal, scoped to installed documentation.
# ---------------------------------------------------------------------------
section "Documentation status"

tbd_count=0
while IFS= read -r doc_file; do
  [[ -n "$doc_file" ]] || continue
  count="$(grep -o '\bTBD\b' "$ROOT/$doc_file" 2>/dev/null | wc -l | tr -d ' ')"
  tbd_count=$((tbd_count + ${count:-0}))
done <<< "$md_paths"
info "TBD markers in installed docs: $tbd_count (expected while the project is in discovery)"
info "Update docs/TASKS.md and docs/KNOWN_ISSUES.md as decisions are made."

summary || exit 1
exit 0
