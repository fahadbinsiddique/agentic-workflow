#!/usr/bin/env bash
# Zero-dependency assertion helpers for agentic-init tests.
# Source this file; do not execute it directly.

TEST_PASS=0
TEST_FAIL=0

t_pass() { printf '[PASS] %s\n' "$1"; TEST_PASS=$((TEST_PASS + 1)); }
t_fail() { printf '[FAIL] %s\n' "$1" >&2; TEST_FAIL=$((TEST_FAIL + 1)); }

t_eq() {
  local expected="$1" actual="$2" label="$3"
  if [[ "$expected" == "$actual" ]]; then
    t_pass "$label"
  else
    t_fail "$label (expected '$expected', got '$actual')"
  fi
}

t_true() {
  local label="$1"; shift
  if "$@"; then t_pass "$label"; else t_fail "$label"; fi
}

t_false() {
  local label="$1"; shift
  if "$@"; then t_fail "$label"; else t_pass "$label"; fi
}

t_status() {
  local expected="$1" label="$2"; shift 2
  local output rc
  output="$("$@" 2>&1)"
  rc=$?
  if [[ "$rc" -eq "$expected" ]]; then
    t_pass "$label"
  else
    t_fail "$label (expected exit $expected, got $rc; output: $output)"
  fi
}

t_output_has() {
  local needle="$1" label="$2"; shift 2
  local output
  output="$("$@" 2>&1)"
  if [[ "$output" == *"$needle"* ]]; then
    t_pass "$label"
  else
    t_fail "$label (missing '$needle'; output: $output)"
  fi
}

# File assertions fail closed: a missing target is a failure for both positive
# and negative checks. A negative check must never pass merely because the file
# it was supposed to inspect does not exist or cannot be read. grep exits 0 for
# a match, 1 for no match, and >1 for an error (for example EACCES), so the
# status must be distinguished rather than treated as a boolean.
t_file_has() {
  local file="$1" needle="$2" label="$3" rc=0
  if [[ ! -f "$file" ]]; then
    t_fail "$label (missing file: $file)"
    return 0
  fi
  grep -qF -- "$needle" "$file" || rc=$?
  case "$rc" in
    0) t_pass "$label" ;;
    1) t_fail "$label (missing '$needle' in $file)" ;;
    *) t_fail "$label (cannot inspect $file: grep exit $rc)" ;;
  esac
}

t_file_lacks() {
  local file="$1" needle="$2" label="$3" rc=0
  if [[ ! -f "$file" ]]; then
    t_fail "$label (missing file: $file)"
    return 0
  fi
  grep -qF -- "$needle" "$file" || rc=$?
  case "$rc" in
    0) t_fail "$label (unexpected '$needle' in $file)" ;;
    1) t_pass "$label" ;;
    *) t_fail "$label (cannot inspect $file: grep exit $rc)" ;;
  esac
}

# Portable literal substring replacement. Unlike sed -i this works with both
# GNU and BSD userlands and leaves the original file's permissions intact.
t_replace_text() {
  local file="$1" pattern="$2" replacement="$3" tmp
  [[ -f "$file" && -n "$pattern" ]] || return 1
  # Patterns and replacements are literal text: awk -v decodes backslash
  # escapes, so callers must pass backslash-free strings.
  tmp="$(mktemp "${file}.XXXXXX")" || return 1
  if ! awk -v p="$pattern" -v r="$replacement" '
    {
      out = ""
      rest = $0
      while ((i = index(rest, p)) > 0) {
        out = out substr(rest, 1, i - 1) r
        rest = substr(rest, i + length(p))
      }
      print out rest
    }
  ' "$file" > "$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  if ! cat "$tmp" > "$file"; then
    rm -f "$tmp"
    return 1
  fi
  rm -f "$tmp"
}

# A locale-independent mtime/size signature for no-op assertions.
t_stat_signature() {
  local file="$1"
  if stat -c '%Y %s' "$file" 2>/dev/null; then return 0; fi
  stat -f '%m %z' "$file" 2>/dev/null
}

# Portable SHA-256 with the same tool preference as production lib/common.sh.
t_hash_file() {
  local file="$1"
  [[ -f "$file" ]] || return 1
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -- "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 -- "$file" | awk '{print $1}'
  else
    return 1
  fi
}

# Content- and symlink-aware tree snapshot. Path-only snapshots can miss an
# in-place content rewrite or a retargeted symlink, so no-write assertions use
# this helper instead of a bare find | sort.
t_snapshot_tree() {
  local root="$1" path rel
  if [[ ! -d "$root" ]]; then
    printf 'MISSING %s\n' "$root"
    return 1
  fi
  find "$root" -print 2>/dev/null | LC_ALL=C sort | while IFS= read -r path; do
    rel="${path#"$root"}"
    if [[ -L "$path" ]]; then
      printf 'L %s -> %s\n' "$rel" "$(readlink "$path")"
    elif [[ -d "$path" ]]; then
      printf 'D %s\n' "$rel"
    elif [[ -f "$path" ]]; then
      printf 'F %s %s\n' "$rel" "$(t_hash_file "$path")"
    else
      printf 'O %s\n' "$rel"
    fi
  done
}

t_summary() {
  printf '\nPassed: %d\nFailed: %d\n' "$TEST_PASS" "$TEST_FAIL"
  (( TEST_FAIL == 0 ))
}
