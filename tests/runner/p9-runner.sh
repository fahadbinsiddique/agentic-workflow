#!/usr/bin/env bash
# P9 runner self-test: suite discovery and assertion helpers must fail closed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-runner.XXXXXX")" || exit 1
cleanup() {
  # Restore read/write permission so a deliberately unreadable probe file can
  # always be removed, then drop the fixture tree.
  chmod -R u+rwX "$TMP_BASE" 2>/dev/null || true
  rm -rf "$TMP_BASE"
}
trap cleanup EXIT

# Run one assertion helper in a fresh shell so its PASS/FAIL counters do not
# affect this suite. The helper's own output is the observation.
run_assertion() {
  local fn="$1"; shift
  bash -c 'source "$1"; shift; "$@"' _ "$ROOT/tests/test-lib.sh" "$fn" "$@" 2>&1
}

expect_assertion() {
  local expected="$1" label="$2" fn="$3"; shift 3
  local out
  out="$(run_assertion "$fn" "$@")"
  case "$expected" in
    pass)
      if [[ "$out" == *"[PASS]"* && "$out" != *"[FAIL]"* ]]; then
        t_pass "$label"
      else
        t_fail "$label (expected PASS; output: $out)"
      fi
      ;;
    fail)
      if [[ "$out" == *"[FAIL]"* ]]; then
        t_pass "$label"
      else
        t_fail "$label (expected FAIL; output: $out)"
      fi
      ;;
    *)
      t_fail "$label (unknown expectation: $expected)"
      ;;
  esac
}

PRESENT="$TMP_BASE/present.txt"
MISSING="$TMP_BASE/missing.txt"
printf 'needle\n' > "$PRESENT"

# --- Positive and negative file assertions fail closed on missing targets. ---
expect_assertion pass "file_has passes for a present needle" \
  t_file_has "$PRESENT" needle "present file"
expect_assertion pass "file_lacks passes for an absent needle" \
  t_file_lacks "$PRESENT" absent "present file"
expect_assertion fail "file_has fails for a missing file" \
  t_file_has "$MISSING" needle "missing file"
expect_assertion fail "file_has fails for a missing needle" \
  t_file_has "$PRESENT" absent "missing needle"
expect_assertion fail "file_lacks fails for a present needle" \
  t_file_lacks "$PRESENT" needle "unexpected needle"
expect_assertion fail "file_lacks fails for a missing file" \
  t_file_lacks "$MISSING" needle "missing negative target"

missing_out="$(run_assertion t_file_lacks "$MISSING" needle "missing negative target")"
if [[ "$missing_out" == *"missing file"* ]]; then
  t_pass "negative assertion names the missing file"
else
  t_fail "negative assertion does not name the missing file (output: $missing_out)"
fi

# --- Unreadable targets must fail for both positive and negative checks. ---
# grep exits 2 on EACCES, so neither helper may treat "cannot read" as a
# normal missing/present result. Root bypasses file permissions, so skip there.
if [[ "$(id -u)" -eq 0 ]]; then
  printf 'SKIP: unreadable-target assertion check requires a non-root user\n'
else
  UNREADABLE="$TMP_BASE/unreadable.txt"
  printf 'secret-needle\n' > "$UNREADABLE"
  chmod 000 "$UNREADABLE"
  for helper in t_file_has t_file_lacks; do
    unreadable_out="$(run_assertion "$helper" "$UNREADABLE" secret-needle "unreadable $helper target")"
    if [[ "$unreadable_out" == *"[FAIL]"* && "$unreadable_out" == *"cannot inspect"* ]]; then
      t_pass "$helper fails closed on an unreadable target"
    else
      t_fail "$helper did not fail closed on an unreadable target (output: $unreadable_out)"
    fi
  done
  chmod 644 "$UNREADABLE"
fi

# --- Snapshot helper detects in-place rewrites and symlink retargeting. ---
SNAP="$TMP_BASE/snapshot"
mkdir -p "$SNAP"
printf 'first\n' > "$SNAP/file.txt"
before="$(t_snapshot_tree "$SNAP")"
printf 'second\n' > "$SNAP/file.txt"
after="$(t_snapshot_tree "$SNAP")"
if [[ "$before" != "$after" ]]; then
  t_pass "snapshot detects an in-place content rewrite"
else
  t_fail "snapshot missed an in-place content rewrite"
fi

printf 'target-a\n' > "$TMP_BASE/target-a"
printf 'target-b\n' > "$TMP_BASE/target-b"
ln -s "$TMP_BASE/target-a" "$SNAP/link"
before="$(t_snapshot_tree "$SNAP")"
ln -sfn "$TMP_BASE/target-b" "$SNAP/link"
after="$(t_snapshot_tree "$SNAP")"
if [[ "$before" != "$after" ]]; then
  t_pass "snapshot detects a retargeted symlink"
else
  t_fail "snapshot missed a retargeted symlink"
fi

missing_snapshot="$(t_snapshot_tree "$TMP_BASE/no-such-root")"
if [[ "$?" -eq 1 && "$missing_snapshot" == MISSING* ]]; then
  t_pass "snapshot reports a missing root"
else
  t_fail "snapshot does not report a missing root (output: $missing_snapshot)"
fi

# --- Real repository discovery is deterministic and non-empty. ---
LIST_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --list)"
LIST_RC=$?
t_eq "0" "$LIST_RC" "run-tests --list exits 0"
LIST_COUNT="$(printf '%s\n' "$LIST_OUTPUT" | sed '/^$/d' | wc -l | tr -d ' ')"
if ((LIST_COUNT > 0)); then
  t_pass "run-tests discovers suites ($LIST_COUNT)"
else
  t_fail "run-tests discovers no suites"
fi
LIST_UNIQUE="$(printf '%s\n' "$LIST_OUTPUT" | sed '/^$/d' | LC_ALL=C sort -u | wc -l | tr -d ' ')"
t_eq "$LIST_COUNT" "$LIST_UNIQUE" "run-tests discovery has no duplicates"
LIST_SORTED="$(printf '%s\n' "$LIST_OUTPUT" | sed '/^$/d' | LC_ALL=C sort)"
t_eq "$LIST_SORTED" "$LIST_OUTPUT" "run-tests discovery is sorted"
for suite in tests/runner/p9-runner.sh tests/installer/p9-failure-paths.sh; do
  if [[ "$LIST_OUTPUT" == *"$suite"* ]]; then
    t_pass "run-tests discovers $suite"
  else
    t_fail "run-tests does not discover $suite"
  fi
done

# --- A new suite is picked up automatically; an empty suite is rejected. ---
DISC="$TMP_BASE/discovery"
mkdir -p "$DISC/tests/alpha" "$DISC/tests/beta" "$DISC/tests/gamma"
printf '#!/usr/bin/env bash\nexit 0\n' > "$DISC/tests/alpha/one.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$DISC/tests/beta/two.sh"
DISC_LIST="$(bash "$ROOT/tests/run-tests.sh" --root "$DISC" --list 2>&1)"
DISC_RC=$?
t_eq "0" "$DISC_RC" "temp-root discovery exits 0"
if [[ "$DISC_LIST" == *"tests/alpha/one.sh"* && "$DISC_LIST" == *"tests/beta/two.sh"* ]]; then
  t_pass "temp-root discovery finds new suites"
else
  t_fail "temp-root discovery missed a new suite (output: $DISC_LIST)"
fi

: > "$DISC/tests/gamma/empty.sh"
EMPTY_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$DISC" 2>&1)"
EMPTY_RC=$?
t_eq "1" "$EMPTY_RC" "empty suite is rejected"
if [[ "$EMPTY_OUTPUT" == *"empty test suite"* ]]; then
  t_pass "empty suite is named"
else
  t_fail "empty suite is not named (output: $EMPTY_OUTPUT)"
fi

rm -f "$DISC/tests/gamma/empty.sh"
RUN_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$DISC" 2>&1)"
RUN_RC=$?
t_eq "0" "$RUN_RC" "discovered temp suites run successfully"
if [[ "$RUN_OUTPUT" == *"Suites discovered: 2"* ]]; then
  t_pass "discovered temp suite count is reported"
else
  t_fail "discovered temp suite count is wrong (output: $RUN_OUTPUT)"
fi

# --- A missing tests directory fails closed in run and --list modes. ---
NO_TESTS="$TMP_BASE/no-tests"
mkdir -p "$NO_TESTS"
MISSING_RUN_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$NO_TESTS" 2>&1)"
MISSING_RUN_RC=$?
t_eq "1" "$MISSING_RUN_RC" "missing tests directory is rejected in run mode"
if [[ "$MISSING_RUN_OUTPUT" == *"missing tests directory"* ]]; then
  t_pass "missing tests directory diagnostic is clear"
else
  t_fail "missing tests directory diagnostic is missing (output: $MISSING_RUN_OUTPUT)"
fi
MISSING_LIST_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$NO_TESTS" --list 2>&1)"
MISSING_LIST_RC=$?
t_eq "1" "$MISSING_LIST_RC" "missing tests directory is rejected in --list mode"
if [[ "$MISSING_LIST_OUTPUT" == *"missing tests directory"* ]]; then
  t_pass "missing tests directory --list diagnostic is clear"
else
  t_fail "missing tests directory --list diagnostic is missing (output: $MISSING_LIST_OUTPUT)"
fi

# --- Empty discovery fails closed in run and --list modes. ---
EMPTY_ROOT="$TMP_BASE/empty-root"
mkdir -p "$EMPTY_ROOT/tests"
EMPTY_RUN_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$EMPTY_ROOT" 2>&1)"
EMPTY_RUN_RC=$?
t_eq "1" "$EMPTY_RUN_RC" "empty discovery is rejected in run mode"
if [[ "$EMPTY_RUN_OUTPUT" == *"no test suites discovered"* ]]; then
  t_pass "empty discovery diagnostic is clear"
else
  t_fail "empty discovery diagnostic is missing (output: $EMPTY_RUN_OUTPUT)"
fi
EMPTY_LIST_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$EMPTY_ROOT" --list 2>&1)"
EMPTY_LIST_RC=$?
t_eq "1" "$EMPTY_LIST_RC" "empty discovery is rejected in --list mode"
if [[ "$EMPTY_LIST_OUTPUT" == *"no test suites discovered"* ]]; then
  t_pass "empty --list discovery diagnostic is clear"
else
  t_fail "empty --list discovery diagnostic is missing (output: $EMPTY_LIST_OUTPUT)"
fi

# --- A failing suite propagates a non-zero exit and a failure count. ---
FAIL_ROOT="$TMP_BASE/fail-root"
mkdir -p "$FAIL_ROOT/tests/fail"
printf '#!/usr/bin/env bash\nexit 1\n' > "$FAIL_ROOT/tests/fail/broken.sh"
FAIL_OUTPUT="$(bash "$ROOT/tests/run-tests.sh" --root "$FAIL_ROOT" 2>&1)"
FAIL_RC=$?
t_eq "1" "$FAIL_RC" "failing suite propagates exit 1"
if [[ "$FAIL_OUTPUT" == *"Suites failed: 1"* ]]; then
  t_pass "failing suite is counted in the summary"
else
  t_fail "failing suite is not counted in the summary (output: $FAIL_OUTPUT)"
fi

t_status 2 "run-tests rejects --root without a value" \
  bash "$ROOT/tests/run-tests.sh" --root
t_status 2 "run-tests rejects an unknown option" \
  bash "$ROOT/tests/run-tests.sh" --bogus
t_status 2 "run-tests rejects an invalid root" \
  bash "$ROOT/tests/run-tests.sh" --root "$TMP_BASE/absent"

t_summary
