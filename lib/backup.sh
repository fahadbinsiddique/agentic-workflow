#!/usr/bin/env bash
# shellcheck shell=bash
# Backup primitives. Functions only write when called with an explicit backup
# directory; the manifest-driven installer uses them for every replacement.

ai_manifest_path() {
  printf '%s/.agentic/manifest.json\n' "$1"
}

ai_backup_root() {
  printf '%s/.agentic/backups\n' "$1"
}

# UTC timestamp + PID gives a collision-resistant, sortable backup name.
ai_backup_name() {
  local stamp
  stamp="$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null || printf 'unknown-time')"
  printf '%s-%s\n' "$stamp" "$$"
}

# Resolve a path that may not exist yet by canonicalizing its nearest existing
# ancestor. This lets containment be checked before any directory is created.
ai_canonical_path() {
  local path="$1"
  local ancestor="$path" tail="" component physical
  while [[ ! -e "$ancestor" ]]; do
    component="$(basename "$ancestor")"
    tail="$component${tail:+/$tail}"
    ancestor="$(dirname "$ancestor")"
    [[ "$ancestor" == "/" ]] && break
  done
  physical="$(cd -P "$ancestor" 2>/dev/null && pwd -P)" || return 1
  if [[ -n "$tail" ]]; then
    printf '%s/%s\n' "$physical" "$tail"
  else
    printf '%s\n' "$physical"
  fi
}

# Compare original and backup with SHA-256.
ai_verify_backup() {
  local original="$1" backup="$2" hash_original hash_backup
  hash_original="$(ai_hash_file "$original")" || return 1
  hash_backup="$(ai_hash_file "$backup")" || return 1
  [[ "$hash_original" == "$hash_backup" ]]
}

# ai_create_backup TARGET RELATIVE_FILE BACKUP_DIR
# Copies one file into BACKUP_DIR under its relative path and verifies the hash.
# Prints the backup path on success. Never accepts an absolute or escaping path.
ai_create_backup() {
  local target="$1" relative="$2" backup_dir="$3"
  local target_real backup_real backup_candidate source dest parent state_root cursor part rest

  ai_safe_relative "$relative" || {
    ai_error "unsafe backup source path: $relative"
    return 1
  }

  target_real="$(cd -P "$target" 2>/dev/null && pwd -P)" || {
    ai_error "backup target is not a directory: $target"
    return 1
  }

  # Lexical checks are not enough: reject a symlink in any path component so a
  # relative path cannot escape the target through a redirected directory.
  cursor="$target_real"
  rest="$relative"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    cursor="$cursor/$part"
    if [[ -L "$cursor" ]]; then
      ai_error "symlink in backup source path: $relative"
      return 1
    fi
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
  done

  source="$target_real/$relative"
  if [[ ! -f "$source" ]]; then
    ai_error "backup source is not a file: $relative"
    return 1
  fi

  state_root="$target_real/.agentic"

  # Validate containment before creating anything. A symlinked state root or
  # an out-of-root backup_dir must be rejected without side effects.
  backup_candidate="$(ai_canonical_path "$backup_dir")" || {
    ai_error "backup directory cannot be resolved: $backup_dir"
    return 1
  }
  if [[ "$backup_candidate" != "$state_root" && "$backup_candidate" != "$state_root/"* ]]; then
    ai_error "backup directory must be inside $state_root"
    return 1
  fi

  mkdir -p "$backup_dir" || return 1
  backup_real="$(cd -P "$backup_dir" 2>/dev/null && pwd -P)" || {
    ai_error "backup directory is not accessible: $backup_dir"
    return 1
  }
  # Re-check after creation in case resolution changed.
  if [[ "$backup_real" != "$state_root" && "$backup_real" != "$state_root/"* ]]; then
    ai_error "backup directory must be inside $state_root"
    return 1
  fi

  dest="$backup_real/$relative"
  parent="$(dirname "$dest")"

  # Reject a pre-existing symlink at the destination or in its parent chain.
  cursor="$backup_real"
  rest="$relative"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    cursor="$cursor/$part"
    if [[ -L "$cursor" ]]; then
      ai_error "symlink in backup destination path: $relative"
      return 1
    fi
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
  done

  mkdir -p "$parent" || return 1
  cp -p "$source" "$dest" || return 1

  if ! ai_verify_backup "$source" "$dest"; then
    ai_error "backup hash mismatch: $relative"
    return 1
  fi

  printf '%s\n' "$dest"
  return 0
}
