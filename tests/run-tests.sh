#!/usr/bin/env bash
# agentic-init zero-dependency test aggregator.
# Discovers every suite under tests/*/*.sh deterministically, refuses empty
# discovery and empty suites, and fails if any suite fails. --list fails closed
# on an empty discovery set too, so it cannot report a vacuous success.
# --root exists for the runner self-test; normal runs always use the repository
# that contains this script.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIST_ONLY=0

while (($#)); do
  case "$1" in
    --list)
      LIST_ONLY=1
      shift
      ;;
    --root)
      if (($# < 2)); then
        printf 'run-tests: --root requires a directory\n' >&2
        exit 2
      fi
      ROOT="$(cd "$2" 2>/dev/null && pwd)" || {
        printf 'run-tests: invalid root: %s\n' "$2" >&2
        exit 2
      }
      shift 2
      ;;
    -h|--help)
      printf 'Usage: %s [--list] [--root DIR]\n' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      printf 'run-tests: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

cd "$ROOT" || exit 1
if [[ ! -d "$ROOT/tests" ]]; then
  printf 'run-tests: missing tests directory: %s/tests\n' "$ROOT" >&2
  exit 1
fi

suites=()
while IFS= read -r suite; do
  [[ -n "$suite" ]] || continue
  rel="${suite#"$ROOT"/}"
  rest="${rel#tests/}"
  # Exactly one directory level below tests/: tests/<dir>/<suite>.sh
  [[ "$rest" == */*.sh ]] || continue
  [[ "$rest" != */*/* ]] || continue
  case "$rel" in
    tests/test-lib.sh|tests/run-tests.sh) continue ;;
  esac
  suites+=("$suite")
done < <(find "$ROOT/tests" -type f -name '*.sh' -print 2>/dev/null | LC_ALL=C sort)

if ((${#suites[@]} == 0)); then
  printf 'run-tests: no test suites discovered under %s/tests/*/*.sh\n' "$ROOT" >&2
  exit 1
fi

if [[ "$LIST_ONLY" == "1" ]]; then
  for suite in ${suites[@]+"${suites[@]}"}; do
    printf '%s\n' "${suite#"$ROOT"/}"
  done
  exit 0
fi

empty=0
for suite in ${suites[@]+"${suites[@]}"}; do
  if [[ ! -s "$suite" ]]; then
    printf 'run-tests: empty test suite: %s\n' "${suite#"$ROOT"/}" >&2
    empty=$((empty + 1))
  fi
done
if ((empty > 0)); then
  printf 'run-tests: refusing to run with %d empty suite(s)\n' "$empty" >&2
  exit 1
fi

suite_fail=0
for suite in ${suites[@]+"${suites[@]}"}; do
  rel="${suite#"$ROOT"/}"
  printf '\n===== %s =====\n' "$rel"
  if bash "$suite"; then
    printf -- '===== %s: PASS =====\n' "$rel"
  else
    printf -- '===== %s: FAIL =====\n' "$rel" >&2
    suite_fail=$((suite_fail + 1))
  fi
done

printf '\n===== Summary =====\n'
printf 'Suites discovered: %d\nSuites failed: %d\n' "${#suites[@]}" "$suite_fail"
((suite_fail == 0)) || exit 1
exit 0
