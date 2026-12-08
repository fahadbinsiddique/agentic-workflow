#!/usr/bin/env bash
# shellcheck shell=bash
# Manifest I/O. JSON is written in a canonical one-record-per-line form so a
# Bash-first CLI can read it with sed/awk without requiring jq or Python.
# All paths are validated with ai_safe_relative before being stored.

AI_MANIFEST_SCHEMA=1
AI_MANIFEST_FILES=()
AI_MANIFEST_HOOKS=()
AI_MANIFEST_INTEGRATIONS=()
AI_MANIFEST_SKILLS=()

ai_source_manifest_path() {
  printf '%s/config/manifest.json\n' "$1"
}

ai_integrations_manifest_path() {
  printf '%s/config/integrations.json\n' "$1"
}

ai_installed_manifest_path() {
  printf '%s/.agentic/manifest.json\n' "$1"
}

ai_load_source_manifest() {
  local root="$1" file
  file="$(ai_source_manifest_path "$root")"
  [[ -s "$file" ]] || {
    ai_error "missing source manifest: ${file#$root/}"
    return 1
  }
  grep -q '"schema": "1"' "$file" || {
    ai_error "unsupported source manifest schema: $file"
    return 1
  }
  printf '%s\n' "$file"
}

# Print src|dst|kind|render for every entry selected by the profile.
# The profile manifest is authoritative; the inventory registry is validated
# against it by ai_validate_profiles before any install is planned.
ai_manifest_entries() {
  local manifest="$1" profile="$2" root
  root="$(cd "$(dirname "$manifest")/.." && pwd)"
  ai_profile_entries "$root" "$profile"
}

# Validate every source path in the manifest before planning anything.
ai_validate_source_entries() {
  local root="$1" manifest="$2"
  local line src dst kind profiles render rc=0
  while IFS= read -r line; do
    IFS='|' read -r src dst kind profiles render <<< "$line"
    if ! ai_safe_relative "$src" || ! ai_safe_relative "$dst"; then
      ai_error "unsafe manifest path: $src -> $dst"
      rc=1
      continue
    fi
    if [[ "$kind" != "managed" && "$kind" != "owned" ]]; then
      ai_error "unknown manifest kind '$kind' for $dst"
      rc=1
    fi
    if [[ "$render" != "raw" && "$render" != "render" ]]; then
      ai_error "unknown manifest render mode '$render' for $dst"
      rc=1
    fi
    [[ -f "$root/$src" && -s "$root/$src" ]] || {
      ai_error "manifest source missing or empty: $src"
      rc=1
    }
  done < <(sed -n 's/.*{"entry":"\([^"]*\)".*/\1/p' "$manifest")
  # Skill sources and destinations are checked against the canonical catalog so
  # unknown IDs, symlinked sources, and malformed metadata fail closed before
  # any target is touched (AEF-009/AEF-015).
  ai_validate_skills "$root" || rc=1
  ai_validate_skill_entries "$root" "$manifest" || rc=1
  return "$rc"
}

ai_manifest_reset() {
  AI_MANIFEST_FILES=()
  AI_MANIFEST_HOOKS=()
  AI_MANIFEST_INTEGRATIONS=()
  AI_MANIFEST_SKILLS=()
}

ai_manifest_add_file() {
  local dst="$1" hash="$2" kind="$3" mode="$4"
  AI_MANIFEST_FILES+=("$dst|$hash|$kind|$mode")
}

ai_manifest_add_hook() {
  local name="$1" owner="$2" hash="$3"
  AI_MANIFEST_HOOKS+=("$name|$owner|$hash")
}

ai_manifest_add_integration() {
  AI_MANIFEST_INTEGRATIONS+=("$1")
}

ai_manifest_add_skill() {
  local record="$1" id enabled
  if [[ "$record" == *"|"* ]]; then
    id="${record%%|*}"
    enabled="${record#*|}"
  else
    id="$record"
    enabled="true"
  fi
  [[ "$enabled" == "true" || "$enabled" == "false" ]] || enabled="true"
  AI_MANIFEST_SKILLS+=("$id|$enabled")
}

# Atomically update enabled states for skills already recorded in an installed
# manifest. All other manifest content is preserved byte-for-byte.
ai_manifest_update_skill_states() {
  local target="$1"; shift
  local dir="$target/.agentic" f tmp line record id enabled suffix
  f="$dir/manifest.json"
  [[ -f "$f" && ! -L "$f" ]] || return 1
  tmp="$dir/.manifest.skills.tmp.$$"
  {
    while IFS= read -r line; do
      for record in "$@"; do
        IFS='|' read -r id enabled <<< "$record"
        [[ "$enabled" == "true" || "$enabled" == "false" ]] || continue
        if [[ "$line" == *"{\"id\":\"$id\",\"enabled\":"* ]]; then
          suffix=""
          [[ "$line" == *, ]] && suffix=","
          line="    {\"id\":\"$id\",\"enabled\":$enabled}$suffix"
        fi
      done
      printf '%s\n' "$line"
    done < "$f"
  } > "$tmp" || {
    rm -f "$tmp"
    return 1
  }
  if ! ai_validate_installed_manifest "$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  if cmp -s "$tmp" "$f"; then
    rm -f "$tmp"
    return 0
  fi
  mv "$tmp" "$f" || {
    rm -f "$tmp"
    return 1
  }
  return 0
}

# Stage a canonical manifest in a same-directory temporary file and print its
# path. The caller records the digest before ai_manifest_commit performs the
# atomic rename, so a SIGKILL can be classified as committed or interrupted.
ai_manifest_stage() {
  local target="$1" version="$2" profile="$3" date="$4" installed_at="$5"
  local dir="$target/.agentic" tmp record id enabled first=1
  [[ -L "$dir" ]] && {
    ai_error "state directory is a symlink: $dir"
    return 1
  }
  mkdir -p "$dir" || return 1
  tmp="$dir/.manifest.json.tmp.$$"

  {
    printf '{\n'
    printf '  "schema": "%s",\n' "$AI_MANIFEST_SCHEMA"
    printf '  "framework_version": "%s",\n' "$version"
    printf '  "profile": "%s",\n' "$profile"
    printf '  "install_date": "%s",\n' "$date"
    printf '  "installed_at": "%s",\n' "$installed_at"
    printf '  "integrations": [\n'
    for record in ${AI_MANIFEST_INTEGRATIONS[@]+"${AI_MANIFEST_INTEGRATIONS[@]}"}; do
      ((first == 1)) || printf ',\n'
      printf '    {"integration":"%s"}' "$record"
      first=0
    done
    ((first == 1)) || printf '\n'
    printf '  ],\n'
    printf '  "skills": [\n'
    first=1
    for record in ${AI_MANIFEST_SKILLS[@]+"${AI_MANIFEST_SKILLS[@]}"}; do
      ((first == 1)) || printf ',\n'
      IFS='|' read -r id enabled <<< "$record"
      printf '    {"id":"%s","enabled":%s}' "$id" "$enabled"
      first=0
    done
    ((first == 1)) || printf '\n'
    printf '  ],\n'
    printf '  "files": [\n'
    first=1
    for record in ${AI_MANIFEST_FILES[@]+"${AI_MANIFEST_FILES[@]}"}; do
      ((first == 1)) || printf ',\n'
      printf '    {"file":"%s"}' "$record"
      first=0
    done
    ((first == 1)) || printf '\n'
    printf '  ],\n'
    printf '  "hooks": [\n'
    first=1
    for record in ${AI_MANIFEST_HOOKS[@]+"${AI_MANIFEST_HOOKS[@]}"}; do
      ((first == 1)) || printf ',\n'
      printf '    {"hook":"%s"}' "$record"
      first=0
    done
    ((first == 1)) || printf '\n'
    printf '  ]\n'
    printf '}\n'
  } > "$tmp" || {
    rm -f "$tmp"
    return 1
  }

  if ! ai_validate_installed_manifest "$tmp"; then
    rm -f "$tmp"
    return 1
  fi

  printf '%s\n' "$tmp"
  return 0
}

# Commit a staged manifest with a single same-filesystem rename. An idempotent
# re-run removes the staged copy without touching the installed manifest.
ai_manifest_commit() {
  local target="$1" tmp="$2"
  local f="$target/.agentic/manifest.json"
  [[ -f "$tmp" ]] || return 1
  [[ -f "$f" ]] && cmp -s "$tmp" "$f" && {
    rm -f "$tmp"
    return 0
  }
  mv "$tmp" "$f" || {
    rm -f "$tmp"
    return 1
  }
  return 0
}

# Backward-compatible single-call writer.
ai_manifest_write() {
  local target="$1" version="$2" profile="$3" date="$4" installed_at="$5"
  local tmp
  tmp="$(ai_manifest_stage "$target" "$version" "$profile" "$date" "$installed_at")" || return 1
  ai_manifest_commit "$target" "$tmp"
}

ai_validate_installed_manifest() {
  local f="$1"
  [[ -s "$f" ]] || {
    ai_error "installed manifest is empty"
    return 1
  }
  # Canonical JSON shape plus a balanced closing brace.
  grep -q '"schema": "1"' "$f" || {
    ai_error "installed manifest has an unsupported schema"
    return 1
  }
  [[ "$(tail -n 1 "$f")" == "}" ]] || {
    ai_error "installed manifest is truncated"
    return 1
  }
  # Record widths differ by type: file=4, hook=3, integration=1 fields.
  local line fields
  while IFS= read -r line; do
    fields="$(awk -F'|' '{print NF}' <<< "$line")"
    [[ "$fields" == "4" ]] || {
      ai_error "malformed installed-manifest file record: $line"
      return 1
    }
  done < <(sed -n 's/.*{"file":"\([^"]*\)".*/\1/p' "$f")
  while IFS= read -r line; do
    fields="$(awk -F'|' '{print NF}' <<< "$line")"
    [[ "$fields" == "3" ]] || {
      ai_error "malformed installed-manifest hook record: $line"
      return 1
    }
  done < <(sed -n 's/.*{"hook":"\([^"]*\)".*/\1/p' "$f")
  while IFS= read -r line; do
    [[ "$line" != *"|"* ]] || {
      ai_error "malformed installed-manifest integration record: $line"
      return 1
    }
  done < <(sed -n 's/.*{"integration":"\([^"]*\)".*/\1/p' "$f")
  local id enabled
  while IFS='|' read -r id enabled; do
    if [[ -z "$id" || -z "$enabled" || \
          "$enabled" != "true" && "$enabled" != "false" ]]; then
      ai_error "malformed installed-manifest skill record: $id|$enabled"
      return 1
    fi
  done < <(sed -n 's/.*{"id":"\([^"]*\)","enabled":\([^}]*\)}.*/\1|\2/p' "$f")
  return 0
}

ai_manifest_field() {
  local target="$1" field="$2" f
  f="$(ai_installed_manifest_path "$target")"
  [[ -f "$f" ]] || return 1
  sed -n "s/.*\"$field\": \"\([^\"]*\)\".*/\1/p" "$f" | head -n 1
}

ai_manifest_files() {
  local target="$1" f
  f="$(ai_installed_manifest_path "$target")"
  [[ -f "$f" ]] || return 0
  sed -n 's/.*{"file":"\([^"]*\)".*/\1/p' "$f"
}

ai_manifest_hooks() {
  local target="$1" f
  f="$(ai_installed_manifest_path "$target")"
  [[ -f "$f" ]] || return 0
  sed -n 's/.*{"hook":"\([^"]*\)".*/\1/p' "$f"
}

ai_manifest_integrations() {
  local target="$1" f
  f="$(ai_installed_manifest_path "$target")"
  [[ -f "$f" ]] || return 0
  sed -n 's/.*{"integration":"\([^"]*\)".*/\1/p' "$f"
}

ai_manifest_skills() {
  local target="$1" f
  f="$(ai_installed_manifest_path "$target")"
  [[ -f "$f" ]] || return 0
  sed -n 's/.*{"id":"\([^"]*\)","enabled":\([^}]*\)}.*/\1|\2/p' "$f"
}

ai_manifest_skill_enabled() {
  local target="$1" skill_id="$2" line
  while IFS= read -r line; do
    IFS='|' read -r id enabled <<< "$line"
    [[ "$id" == "$skill_id" && "$enabled" == "true" ]] && return 0
  done < <(ai_manifest_skills "$target")
  return 1
}
