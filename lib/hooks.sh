#!/usr/bin/env bash
# shellcheck shell=bash
# Git hook installation with chaining. An existing, different hook is never
# overwritten: it is preserved as <hook>.agentic-init-user and a wrapper runs
# the user hook first, then the framework hook.

AI_HOOK_MARKER='# agentic-init:managed-hook-chain'

ai_hook_names() {
  printf '%s\n' pre-commit pre-push
}

# Print the Git hooks directory, or nothing when TARGET is not a Git work tree.
ai_hook_dir() {
  local target="$1" path
  command -v git >/dev/null 2>&1 || return 1
  path="$(git -C "$target" rev-parse --git-path hooks 2>/dev/null)" || return 1
  [[ -n "$path" ]] || return 1
  if [[ "$path" != /* ]]; then
    path="$(cd "$target" && pwd -P)/$path"
  fi
  printf '%s\n' "$path"
}

ai_hook_wrapper() {
  local user_hook="$1" framework_hook="$2"
  cat <<EOF
#!/usr/bin/env bash
$AI_HOOK_MARKER
# The original project hook runs first. The framework hook always runs after
# it; the wrapper exits non-zero if either hook fails.
set -uo pipefail
rc=0
if [[ -f "$user_hook" && -x "$user_hook" ]]; then
  "$user_hook" "\$@" || rc=\$?
fi
if [[ -f "$framework_hook" && -x "$framework_hook" ]]; then
  "$framework_hook" "\$@" || hook_rc=\$?
  [[ "\${hook_rc:-0}" == "0" ]] || rc="\${hook_rc}"
fi
exit "\$rc"
EOF
}

ai_hook_drop_partial() {
  local f
  for f in "$@"; do
    rm -f "$f"
  done
}

# Install or chain one hook. BACKUP_DIR is inside the target state root.
# Records "name|owner|hash" on stdout for the installed manifest.
# Owner is "framework-new" only when this call created the hook; callers use
# that value for rollback and store "framework" in the manifest.
ai_hook_install() {
  local target="$1" name="$2" src="$3" backup_dir="$4"
  local hook_dir dest user_copy fw_copy tmp hash hook_backup
  local -a partial=()
  hook_dir="$(ai_hook_dir "$target")" || {
    ai_warn "not a Git work tree; skipping hook $name"
    return 0
  }
  mkdir -p "$hook_dir" || return 1
  dest="$hook_dir/$name"
  user_copy="$dest.agentic-init-user"
  fw_copy="$dest.agentic-init-framework"
  hash="$(ai_hash_file "$src")" || return 1

  if [[ -L "$dest" ]]; then
    ai_warn "hook $name is a symlink; skipping to avoid redirecting execution"
    return 0
  fi

  if [[ -f "$dest" ]] && grep -qF "$AI_HOOK_MARKER" "$dest" 2>/dev/null; then
    if [[ -f "$fw_copy" ]] && [[ "$(ai_hash_file "$fw_copy")" == "$hash" ]]; then
      printf '%s|chained|%s\n' "$name" "$hash"
      return 0
    fi
    cp "$src" "$fw_copy" || return 1
    if ! chmod +x "$fw_copy"; then
      rm -f "$fw_copy"
      return 1
    fi
    printf '%s|chained|%s\n' "$name" "$hash"
    return 0
  fi

  if [[ ! -e "$dest" ]]; then
    cp "$src" "$dest" || return 1
    if ! chmod +x "$dest"; then
      rm -f "$dest"
      return 1
    fi
    printf '%s|framework-new|%s\n' "$name" "$hash"
    return 0
  fi

  if [[ -f "$dest" ]] && [[ "$(ai_hash_file "$dest" 2>/dev/null)" == "$hash" ]]; then
    printf '%s|framework|%s\n' "$name" "$hash"
    return 0
  fi

  # Different existing hook: preserve, chain, and back it up. Hook files live
  # outside the target tree, so they are copied into the state backup root.
  hook_backup="$backup_dir/hooks/$name"
  mkdir -p "$(dirname "$hook_backup")" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  cp -p "$dest" "$hook_backup" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  partial+=("$hook_backup")
  ai_verify_backup "$dest" "$hook_backup" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  cp -p "$dest" "$user_copy" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  partial+=("$user_copy")
  cp "$src" "$fw_copy" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  partial+=("$fw_copy")
  if ! chmod +x "$fw_copy"; then
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1
  fi
  tmp="$dest.agentic-init-new"
  ai_hook_wrapper "$user_copy" "$fw_copy" > "$tmp" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  partial+=("$tmp")
  if ! chmod +x "$tmp"; then
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1
  fi
  mv "$tmp" "$dest" || {
    ai_hook_drop_partial ${partial[@]+"${partial[@]}"}; return 1;
  }
  printf '%s|chained|%s\n' "$name" "$hash"
  return 0
}

# ai_hook_remove TARGET NAME [EXPECTED_HASH] [FORCE]
# Restores a chained user hook, removes a framework hook that still matches the
# recorded hash, and preserves any other user modification with a warning.
ai_hook_remove() {
  local target="$1" name="$2" expected_hash="${3:-}" force="${4:-0}"
  local hook_dir dest user_copy fw_copy current_hash
  hook_dir="$(ai_hook_dir "$target")" || return 0
  dest="$hook_dir/$name"
  user_copy="$dest.agentic-init-user"
  fw_copy="$dest.agentic-init-framework"

  # A symlink must be checked before any restore: replacing it would redirect
  # execution to an unrelated file outside the hook directory.
  if [[ -L "$dest" ]]; then
    ai_warn "hook $name is a symlink; leaving it and its copies untouched"
    return 0
  fi

  if [[ -f "$user_copy" ]]; then
    mv "$user_copy" "$dest" || return 1
    chmod +x "$dest" 2>/dev/null || true
    rm -f "$fw_copy" || return 1
    return 0
  fi

  if [[ -f "$dest" ]] && grep -qF "$AI_HOOK_MARKER" "$dest" 2>/dev/null; then
    rm -f "$dest" || return 1
    rm -f "$fw_copy" || return 1
    return 0
  fi

  if [[ -f "$dest" ]]; then
    current_hash="$(ai_hash_file "$dest" 2>/dev/null || true)"
    if [[ -n "$expected_hash" && "$current_hash" == "$expected_hash" ]]; then
      rm -f "$dest" || return 1
    elif [[ "$force" == "1" ]]; then
      ai_warn "hook $name was modified after installation; preserving it despite --force"
    else
      ai_warn "hook $name was modified after installation; use --force to back up and remove"
      rm -f "$fw_copy" || return 1
      return "$AI_EXIT_CONFLICT"
    fi
  fi

  rm -f "$fw_copy" || return 1
  return 0
}
