#!/usr/bin/env bash
# P3 managed-block merge tests. User-owned content must never be lost.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
# shellcheck source=../../lib/common.sh
source lib/common.sh
# shellcheck source=../../lib/merge.sh
source lib/merge.sh

TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-merge.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

printf 'framework rule A\nframework rule B\n' > "$TMP_BASE/content.txt"
printf '# My Project Rules\n\nKeep my content.\n' > "$TMP_BASE/user.md"

# New file: block only.
t_status 0 "merge creates a new managed file" ai_block_merge "$TMP_BASE/content.txt" "$TMP_BASE/missing.md" "$TMP_BASE/out.md"
t_output_has "agentic-init:begin" "new file has begin marker" cat "$TMP_BASE/out.md"
t_output_has "framework rule A" "new file has framework content" cat "$TMP_BASE/out.md"

# Existing user file: user content preserved, block appended.
t_status 0 "merge into an existing user file" ai_block_merge "$TMP_BASE/content.txt" "$TMP_BASE/user.md" "$TMP_BASE/out2.md"
t_output_has "Keep my content." "user content preserved" cat "$TMP_BASE/out2.md"
t_output_has "framework rule B" "framework content added" cat "$TMP_BASE/out2.md"
user_line="$(grep -n 'Keep my content.' "$TMP_BASE/out2.md" | cut -d: -f1)"
block_line="$(grep -n 'agentic-init:begin' "$TMP_BASE/out2.md" | cut -d: -f1)"
if (( user_line < block_line )); then t_pass "user content precedes the managed block"; else t_fail "user content precedes the managed block"; fi

# Idempotency: merging the merged file yields the same bytes.
t_status 0 "second merge succeeds" ai_block_merge "$TMP_BASE/content.txt" "$TMP_BASE/out2.md" "$TMP_BASE/out3.md"
if cmp -s "$TMP_BASE/out2.md" "$TMP_BASE/out3.md"; then t_pass "merge is idempotent"; else t_fail "merge is idempotent"; fi

# Update: block content changes, user content is untouched.
printf 'framework rule A v2\n' > "$TMP_BASE/content2.txt"
t_status 0 "updated block merge succeeds" ai_block_merge "$TMP_BASE/content2.txt" "$TMP_BASE/out2.md" "$TMP_BASE/out4.md"
t_output_has "framework rule A v2" "updated framework content present" cat "$TMP_BASE/out4.md"
if grep -q 'framework rule B' "$TMP_BASE/out4.md"; then t_fail "stale block content removed"; else t_pass "stale block content removed"; fi
t_output_has "Keep my content." "user content survives an update" cat "$TMP_BASE/out4.md"

# Strip: only the block is removed.
t_status 0 "block strip succeeds" ai_block_strip "$TMP_BASE/out4.md" "$TMP_BASE/stripped.md"
if cmp -s "$TMP_BASE/stripped.md" "$TMP_BASE/user.md"; then t_pass "strip restores the original user file"; else t_fail "strip restores the original user file"; fi

# Malformed and duplicate markers are rejected.
printf 'begin only\n%s\n' "$AI_BLOCK_BEGIN" > "$TMP_BASE/bad.md"
if ai_block_merge "$TMP_BASE/content.txt" "$TMP_BASE/bad.md" "$TMP_BASE/bad-out.md" >/dev/null 2>&1; then
  t_fail "malformed block is rejected"
else
  t_pass "malformed block is rejected"
fi
printf '%s\na\n%s\nb\n%s\nc\n%s\n' "$AI_BLOCK_BEGIN" "$AI_BLOCK_END" "$AI_BLOCK_BEGIN" "$AI_BLOCK_END" > "$TMP_BASE/dup.md"
if ai_block_merge "$TMP_BASE/content.txt" "$TMP_BASE/dup.md" "$TMP_BASE/dup-out.md" >/dev/null 2>&1; then
  t_fail "duplicate blocks are rejected"
else
  t_pass "duplicate blocks are rejected"
fi
t_true "managed file is detected" ai_block_is_managed "$TMP_BASE/out2.md"
if ai_block_is_managed "$TMP_BASE/user.md"; then t_fail "unmanaged file is not misdetected"; else t_pass "unmanaged file is not misdetected"; fi

t_summary
