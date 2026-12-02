#!/usr/bin/env bash
# shellcheck shell=bash
# Crash-safe transaction journal for installer apply operations.
# The journal is written before the first target mutation and removed only
# after the atomic manifest commit. It uses no signal traps: SIGKILL leaves a
# detectable journal that `agentic-init --recover` can reverse safely.

AI_JOURNAL_SCHEMA=1

ai_transaction_path() {
  printf '%s/.agentic/TRANSACTION\n' "$1"
}

# A transaction is pending when a readable journal exists and is not proven
# committed, or when an atomic journal write was interrupted.
#
# Return 0 = pending, 1 = valid not-pending, AI_EXIT_VALIDATION = invalid.
# A journal is never trusted before ai_journal_validate accepts it. In particular,
# status=committed is not a shortcut around schema/path/digest validation.
ai_transaction_pending() {
  local target="$1" journal status commit_hash current_hash manifest
  journal="$(ai_transaction_path "$target")"
  if [[ -f "$journal" ]]; then
    ai_journal_validate "$target" || return "$AI_EXIT_VALIDATION"
    status="$(ai_journal_read_field "$target" status)"
    commit_hash="$(ai_journal_read_field "$target" commit_hash)"
    manifest="$target/.agentic/manifest.json"
    if [[ -n "$commit_hash" && -f "$manifest" && ! -L "$manifest" ]]; then
      current_hash="$(ai_hash_file "$manifest" 2>/dev/null || true)"
      if [[ "$current_hash" == "$commit_hash" ]]; then
        # A committed transaction is not pending only with digest proof.
        return 1
      fi
    fi
    # A committed journal without matching commit proof is not silently valid.
    [[ "$status" == "committed" ]] && return "$AI_EXIT_VALIDATION"
    return 0
  fi
  if [[ -d "$target/.agentic" ]] && \
     find "$target/.agentic" -maxdepth 1 -type f -name '.TRANSACTION.tmp.*' \
       -print -quit 2>/dev/null | grep -q .; then
    return 0
  fi
  return 1
}

ai_transaction_state() {
  local target="$1" rc=0
  ai_transaction_pending "$target" || rc=$?
  if [[ "$rc" == "$AI_EXIT_VALIDATION" ]]; then
    return "$rc"
  fi
  if [[ "$rc" == "0" ]]; then
    printf 'interrupted\n'
  else
    ai_install_state "$target"
  fi
}

# Atomically publish a journal built from an in-memory lines file.
ai_journal_write() {
  local target="$1" lines_file="$2" id="$3" status="$4"
  local dir="$target/.agentic" final tmp
  [[ -L "$dir" ]] && {
    ai_error "state directory is a symlink: $dir"
    return 1
  }
  mkdir -p "$dir" || return 1
  final="$dir/TRANSACTION"
  tmp="$dir/.TRANSACTION.tmp.$$"
  {
    printf 'schema|%s\n' "$AI_JOURNAL_SCHEMA"
    printf 'id|%s\n' "$id"
    printf 'status|%s\n' "$status"
    cat "$lines_file"
  } > "$tmp" || {
    rm -f "$tmp"
    return 1
  }
  [[ -s "$tmp" ]] || {
    rm -f "$tmp"
    return 1
  }
  mv "$tmp" "$final" || {
    rm -f "$tmp"
    return 1
  }
  return 0
}

ai_journal_read_field() {
  local target="$1" key="$2" journal
  journal="$(ai_transaction_path "$target")"
  [[ -f "$journal" ]] || return 1
  awk -v k="$key" '
    index($0, k "|") == 1 { print substr($0, length(k) + 2); exit }
  ' "$journal"
}

ai_journal_set_field() {
  local target="$1" key="$2" value="$3"
  local dir="$target/.agentic" journal tmp
  journal="$dir/TRANSACTION"
  [[ -f "$journal" && ! -L "$journal" ]] || return 1
  tmp="$dir/.TRANSACTION.tmp.$$"
  awk -v k="$key" -v v="$value" '
    BEGIN { found = 0 }
    index($0, k "|") == 1 { print k "|" v; found = 1; next }
    { print }
    END { if (!found) print k "|" v }
  ' "$journal" > "$tmp" || {
    rm -f "$tmp"
    return 1
  }
  mv "$tmp" "$journal" || {
    rm -f "$tmp"
    return 1
  }
  return 0
}

ai_journal_remove() {
  local target="$1" dir="$target/.agentic"
  rm -f "$dir/TRANSACTION"
  find "$dir" -maxdepth 1 -type f -name '.TRANSACTION.tmp.*' -delete 2>/dev/null || true
  return 0
}
