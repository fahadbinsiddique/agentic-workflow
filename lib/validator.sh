#!/usr/bin/env bash
# shellcheck shell=bash
# Preflight and integrity validation. Read-only: never creates or modifies files.

# Adapter markers may only include safe, existing, non-symlink framework files.
# Nested markers are rejected so installation cannot recurse or chain includes.
ai_validate_include_path() {
  local root="$1" rel="$2" path current rest part
  ai_safe_relative "$rel" || return 1
  path="$root/$rel"
  current="$root"
  rest="$rel"
  # Reject a symlink in any path component, not just the final file, so the
  # include cannot escape the framework source root through a linked folder.
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    if [[ -n "$part" ]]; then
      [[ "$part" == ".." ]] && return 1
      current="$current/$part"
      [[ -L "$current" ]] && return 1
    fi
    if [[ "$rest" == */* ]]; then
      rest="${rest#*/}"
    else
      rest=""
    fi
  done
  [[ -f "$path" && ! -L "$path" && -r "$path" ]] || return 1
  ! grep -q 'agentic-init:include' "$path" || return 1
  return 0
}

ai_validate_adapter_includes() {
  local root="$1" rc=0 file line rel
  local include_re='^<!--[[:space:]]+agentic-init:include[[:space:]]+([^[:space:]]+)[[:space:]]+-->$'
  while IFS= read -r file; do
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ "$line" =~ $include_re ]] || continue
      rel="${BASH_REMATCH[1]}"
      if ! ai_validate_include_path "$root" "$rel"; then
        ai_error "invalid adapter include in ${file#$root/}: $rel"
        rc=1
      fi
    done < "$file"
  done < <(find "$root/adapters" "$root/framework" -type f -name '*.md' 2>/dev/null)
  return "$rc"
}

# Verify that the framework source tree is complete enough to run safely.
ai_validate_framework() {
  local root="$1" rc=0 file version

  local required=(
    VERSION README.md
    config/manifest.json config/integrations.json config/detection.json
    bin/agentic-init
    lib/common.sh lib/validator.sh lib/backup.sh lib/manifest.sh
    lib/render.sh lib/merge.sh lib/hooks.sh lib/integrations.sh lib/detector.sh
    lib/journal.sh lib/installer.sh
    framework/core/AGENTS.md
    framework/docs/AGENT_WORKFLOW.md
    framework/hooks/pre-commit framework/hooks/pre-push
    tests/structure/p1-structure.sh
  )
  for file in ${required[@]+"${required[@]}"}; do
    [[ -s "$root/$file" ]] || {
      ai_error "framework file missing or empty: $file"
      rc=1
    }
  done

  [[ -x "$root/bin/agentic-init" ]] || {
    ai_error "bin/agentic-init is not executable"
    rc=1
  }

  version="$(ai_read_version "$root")" || {
    ai_error "VERSION is unreadable"
    rc=1
  }
  if [[ -n "$version" ]] && [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]+)?$ ]]; then
    ai_error "invalid VERSION format: $version"
    rc=1
  fi

  for file in "$root"/bin/agentic-init "$root"/lib/*.sh; do
    bash -n "$file" 2>/dev/null || {
      ai_error "shell syntax error: ${file#$root/}"
      rc=1
    }
  done

  ai_validate_adapter_includes "$root" || rc=1

  return "$rc"
}

# A target must already exist as a readable, writable directory. Creating a
# target is intentionally not done here: the caller decides whether to create.
ai_validate_target() {
  local target="$1"
  if [[ -z "$target" ]]; then
    ai_error "target path is empty"
    return 1
  fi
  if [[ ! -e "$target" ]]; then
    ai_error "target path does not exist: $target"
    return 1
  fi
  if [[ ! -d "$target" ]]; then
    ai_error "target is not a directory: $target"
    return 1
  fi
  if [[ ! -r "$target" || ! -w "$target" ]]; then
    ai_error "target is not readable and writable: $target"
    return 1
  fi
  return 0
}

# Report installation state without parsing a manifest that does not exist yet.
ai_install_state() {
  local target="$1"
  local state_dir="$target/.agentic"
  local manifest="$state_dir/manifest.json"
  local extra

  if [[ ! -e "$state_dir" && ! -L "$state_dir" ]]; then
    printf 'not-installed\n'
  elif [[ -f "$manifest" ]]; then
    printf 'installed\n'
  elif [[ -d "$state_dir" && ! -L "$state_dir" ]]; then
    # A successful removal leaves only retained backups. That is a consistent
    # not-installed state, not an unreadable installation (AEF-009).
    extra="$(find "$state_dir" -mindepth 1 -maxdepth 1 ! -name backups -print -quit 2>/dev/null || true)"
    if [[ -z "$extra" && -d "$state_dir/backups" ]]; then
      printf 'not-installed\n'
    else
      printf 'unknown\n'
    fi
  else
    printf 'unknown\n'
  fi
  return 0
}
