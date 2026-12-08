#!/usr/bin/env bash
# shellcheck shell=bash
# Deterministic template rendering. Unknown values become TBD; nothing is
# guessed from stack or product context. install_date comes from the installed
# manifest on re-runs so rendered content is idempotent.

AI_CTX_PROJECT_NAME="TBD"
AI_CTX_VERSION="TBD"
AI_CTX_INSTALL_DATE="TBD"
AI_CTX_DATE="TBD"
AI_CTX_PROJECT_DESCRIPTION="TBD"
AI_CTX_PROJECT_STATUS="TBD"
AI_CTX_APPLICATION_STATE="TBD"
AI_CTX_TECH_STACK="TBD"
AI_CTX_REQUIREMENTS_STATE="TBD"
AI_CTX_REPOSITORY_STATE="TBD"
AI_CTX_CI_SYSTEM="TBD"
AI_CTX_CI_STATUS="TBD"
AI_CTX_BRANCH="TBD"
AI_CTX_HEAD="TBD"
AI_CTX_TASK_ID="TBD"
AI_CTX_TITLE="TBD"
AI_CTX_TYPE="TBD"

ai_render_init_context() {
  local target="$1" version="$2" install_date="$3"
  AI_CTX_PROJECT_NAME="$(basename "$target")"
  AI_CTX_VERSION="$version"
  AI_CTX_INSTALL_DATE="$install_date"
  AI_CTX_DATE="$install_date"
  if command -v git >/dev/null 2>&1; then
    AI_CTX_BRANCH="$(git -C "$target" branch --show-current 2>/dev/null || true)"
    AI_CTX_HEAD="$(git -C "$target" rev-parse --short HEAD 2>/dev/null || true)"
  fi
  [[ -n "$AI_CTX_BRANCH" ]] || AI_CTX_BRANCH="TBD"
  [[ -n "$AI_CTX_HEAD" ]] || AI_CTX_HEAD="TBD"
}

# Map one template placeholder to its context value. A case statement avoids
# Bash 4 associative arrays so rendering works on Bash 3.2.
ai_render_value() {
  case "$1" in
    PROJECT_NAME)        printf '%s' "$AI_CTX_PROJECT_NAME" ;;
    FRAMEWORK_VERSION)   printf '%s' "$AI_CTX_VERSION" ;;
    INSTALL_DATE)        printf '%s' "$AI_CTX_INSTALL_DATE" ;;
    DATE)                printf '%s' "$AI_CTX_DATE" ;;
    PROJECT_DESCRIPTION) printf '%s' "$AI_CTX_PROJECT_DESCRIPTION" ;;
    PROJECT_STATUS)      printf '%s' "$AI_CTX_PROJECT_STATUS" ;;
    APPLICATION_STATE)   printf '%s' "$AI_CTX_APPLICATION_STATE" ;;
    TECH_STACK)          printf '%s' "$AI_CTX_TECH_STACK" ;;
    REQUIREMENTS_STATE)  printf '%s' "$AI_CTX_REQUIREMENTS_STATE" ;;
    REPOSITORY_STATE)    printf '%s' "$AI_CTX_REPOSITORY_STATE" ;;
    CI_SYSTEM)           printf '%s' "$AI_CTX_CI_SYSTEM" ;;
    CI_STATUS)           printf '%s' "$AI_CTX_CI_STATUS" ;;
    BRANCH)              printf '%s' "$AI_CTX_BRANCH" ;;
    HEAD)                printf '%s' "$AI_CTX_HEAD" ;;
    TASK_ID)             printf '%s' "$AI_CTX_TASK_ID" ;;
    TITLE)               printf '%s' "$AI_CTX_TITLE" ;;
    TYPE)                printf '%s' "$AI_CTX_TYPE" ;;
    *) return 1 ;;
  esac
}

# Render to stdout. Uses parameter expansion so '&', '\' and '|' in a value
# are literal, unlike sed replacement text.
ai_render_stream() {
  local src="$1"
  local line key value
  local keys=(PROJECT_NAME FRAMEWORK_VERSION INSTALL_DATE DATE \
    PROJECT_DESCRIPTION PROJECT_STATUS APPLICATION_STATE TECH_STACK \
    REQUIREMENTS_STATE REPOSITORY_STATE CI_SYSTEM CI_STATUS BRANCH HEAD \
    TASK_ID TITLE TYPE)
  while IFS= read -r line || [[ -n "$line" ]]; do
    for key in ${keys[@]+"${keys[@]}"}; do
      value="$(ai_render_value "$key")" || continue
      line="${line//\{\{$key\}\}/$value}"
    done
    printf '%s\n' "$line"
  done < "$src"
}

# Expand a single-level include marker from the framework source root. The
# path is validated by ai_validate_include_path before any content is read.
ai_expand_includes() {
  local src="$1" root="$2" output="$3"
  local line rel target
  local include_re='^<!--[[:space:]]+agentic-init:include[[:space:]]+([^[:space:]]+)[[:space:]]+-->$'
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ $include_re ]]; then
      rel="${BASH_REMATCH[1]}"
      ai_validate_include_path "$root" "$rel" || return 1
      target="$root/$rel"
      cat "$target" || return 1
    else
      printf '%s\n' "$line"
    fi
  done < "$src" > "$output"
}

# Produce the desired bytes for a manifest entry. The optional fourth argument
# is the framework source root, required only when a source contains includes.
ai_materialize() {
  local src="$1" mode="$2" output="$3" root="${4:-}"
  local expanded="" rc=0 executable=0
  [[ -x "$src" ]] && executable=1
  if grep -q 'agentic-init:include' "$src"; then
    [[ -n "$root" ]] || return 1
    expanded="$(mktemp)" || return 1
    if ! ai_expand_includes "$src" "$root" "$expanded"; then
      rm -f "$expanded"
      return 1
    fi
    src="$expanded"
  fi
  if [[ "$mode" == "render" ]]; then
    ai_render_stream "$src" > "$output" || rc=1
  else
    cp "$src" "$output" || rc=1
  fi
  if ((rc == 0)) && ((executable == 1)); then
    chmod +x "$output" || rc=1
  fi
  [[ -z "$expanded" ]] || rm -f "$expanded"
  return "$rc"
}

ai_has_placeholders() {
  grep -q '{{[A-Z_]*}}' "$1"
}
