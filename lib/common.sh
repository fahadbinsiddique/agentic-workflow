#!/usr/bin/env bash
# shellcheck shell=bash
# Shared constants and helpers for agentic-init. No filesystem writes here.

AI_EXIT_OK=0
AI_EXIT_ERROR=1
AI_EXIT_USAGE=2
AI_EXIT_NOT_IMPLEMENTED=3
AI_EXIT_PREFLIGHT=4
AI_EXIT_CONFLICT=5
AI_EXIT_VALIDATION=6

ai_log() { printf '[agentic-init] %s\n' "$*"; }
ai_warn() { printf '[agentic-init:warn] %s\n' "$*" >&2; }
ai_error() { printf '[agentic-init:error] %s\n' "$*" >&2; }

ai_require_command() { command -v "$1" >/dev/null 2>&1; }

# Print a SHA-256 hex digest, or fail if no portable tool is available.
ai_hash_file() {
  local file="$1"
  [[ -f "$file" ]] || return 1
  if ai_require_command sha256sum; then
    sha256sum -- "$file" | awk '{print $1}'
  elif ai_require_command shasum; then
    shasum -a 256 -- "$file" | awk '{print $1}'
  else
    return 1
  fi
}

ai_read_version() {
  local root="$1"
  local version
  [[ -r "$root/VERSION" ]] || return 1
  version="$(tr -d '[:space:]' < "$root/VERSION")"
  [[ -n "$version" ]] || return 1
  printf '%s' "$version"
}

# Reject unsafe relative paths before they are joined with a target root.
# Uses parameter expansion instead of word splitting so glob characters in a
# manifest path can never expand into unrelated files.
ai_safe_relative() {
  local rel="$1" rest part
  [[ -n "$rel" ]] || return 1
  [[ "$rel" != /* ]] || return 1
  rest="$rel"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    [[ "$part" == ".." ]] && return 1
    if [[ "$rest" == */* ]]; then
      rest="${rest#*/}"
    else
      rest=""
    fi
  done
  return 0
}
