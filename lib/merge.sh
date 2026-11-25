#!/usr/bin/env bash
# shellcheck shell=bash
# Managed-block merge. Content outside the markers is user-owned and is copied
# through unchanged; only the delimited region is framework-owned.

AI_BLOCK_BEGIN='<!-- agentic-init:begin -->'
AI_BLOCK_END='<!-- agentic-init:end -->'

ai_block_counts() {
  local file="$1" begins ends
  begins="$(grep -c -F -x "$AI_BLOCK_BEGIN" "$file" 2>/dev/null || true)"
  ends="$(grep -c -F -x "$AI_BLOCK_END" "$file" 2>/dev/null || true)"
  printf '%s %s\n' "${begins:-0}" "${ends:-0}"
}

ai_block_validate() {
  local file="$1" begins ends
  [[ -f "$file" ]] || return 0
  read -r begins ends < <(ai_block_counts "$file")
  if (( begins != ends || begins > 1 )); then
    ai_error "malformed managed block in $file (begin=$begins end=$ends)"
    return 1
  fi
  return 0
}

# Merge framework content (file 1) into an optional existing file (file 2),
# writing the result to file 3. A malformed block is a hard error.
ai_block_merge() {
  local content_file="$1" existing="$2" output="$3"
  local line inside=0 seen=0 begins ends
  : > "$output" || return 1
  ai_block_validate "$existing" || return 1

  if [[ -f "$existing" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      if [[ "$line" == "$AI_BLOCK_BEGIN" ]]; then
        if (( inside != 0 || seen != 0 )); then
          ai_error "malformed managed block in $existing (nested begin)"
          return 1
        fi
        inside=1
        seen=$((seen + 1))
        printf '%s\n' "$line" >> "$output"
        cat "$content_file" >> "$output" || return 1
        continue
      fi
      if [[ "$line" == "$AI_BLOCK_END" ]]; then
        if (( inside != 1 )); then
          ai_error "malformed managed block in $existing (end before begin)"
          return 1
        fi
        inside=0
        printf '%s\n' "$line" >> "$output"
        continue
      fi
      if (( inside == 0 )); then
        printf '%s\n' "$line" >> "$output"
      fi
    done < "$existing"
    if (( inside != 0 )); then
      ai_error "malformed managed block in $existing (unclosed begin)"
      return 1
    fi
  fi

  if (( seen == 0 )); then
    printf '%s\n' "$AI_BLOCK_BEGIN" >> "$output"
    cat "$content_file" >> "$output" || return 1
    printf '%s\n' "$AI_BLOCK_END" >> "$output"
  fi
  return 0
}

# Remove the managed block and all framework content. Used by --remove.
ai_block_strip() {
  local file="$1" output="$2"
  local line inside=0
  : > "$output" || return 1
  ai_block_validate "$file" || return 1

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "$AI_BLOCK_BEGIN" ]]; then
      inside=1
      continue
    fi
    if [[ "$line" == "$AI_BLOCK_END" ]]; then
      inside=0
      continue
    fi
    (( inside == 1 )) && continue
    printf '%s\n' "$line" >> "$output"
  done < "$file"
  (( inside == 0 )) || {
    ai_error "malformed managed block in $file (unclosed begin)"
    return 1
  }
  return 0
}

ai_block_is_managed() {
  local file="$1" begins ends
  [[ -f "$file" ]] || return 1
  read -r begins ends < <(ai_block_counts "$file")
  (( begins == 1 && ends == 1 ))
}
