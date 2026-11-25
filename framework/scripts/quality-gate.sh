#!/usr/bin/env bash
# Run the project quality gate.
# - Always validates documentation.
# - Runs stack-specific commands configured in .agent/quality.conf.
# - Never reports PASS when no application check ran.
# - Reports skipped checks explicitly; a skip is never a pass.
#
# Modes:
#   --docs-only  Documentation validation only. Explicit bootstrap waiver.
#   --fast       Documentation, formatting, and lint.
#   --full       Documentation, setup, format, lint, typecheck, test, e2e,
#                build, migrations, and security.
#   --ci         Same checks as --full, for non-interactive use.
#
# Exit codes:
#   0  All configured checks passed and at least one application check ran.
#   1  A configured check failed.
#   2  Documentation passed, but no application check is configured.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

MODE="full"
CONFIG="$ROOT/.agent/quality.conf"

usage() {
  cat <<'EOF'
Usage: scripts/quality-gate.sh [--docs-only|--fast|--full|--ci]

Modes:
  --docs-only  Validate documentation only (explicit bootstrap waiver)
  --fast       Documentation + formatting + lint (suitable for pre-commit)
  --full       Documentation + setup + format + lint + typecheck + test + e2e
               + build + migration + security
  --ci         Same checks as --full; non-interactive

Options:
  --help       Show this help

Configuration:
  .agent/quality.conf

Exit codes:
  0  All configured checks passed and at least one application check ran
  1  A configured check failed
  2  Documentation passed, but no application check is configured
     (INCOMPLETE — not a pass)
EOF
}

for arg in "$@"; do
  case "$arg" in
    --docs-only) MODE="docs" ;;
    --fast) MODE="fast" ;;
    --full) MODE="full" ;;
    --ci) MODE="full" ;;
    --help|-h) usage; exit 0 ;;
    *)
      printf 'Unknown argument: %s\n\n' "$arg" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -f "$CONFIG" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG"
else
  printf '[WARN] Missing %s; all stack-specific checks will be skipped.\n' "$CONFIG"
fi

: "${SETUP_CMD:=}"
: "${FORMAT_CHECK_CMD:=}"
: "${LINT_CMD:=}"
: "${TYPECHECK_CMD:=}"
: "${TEST_CMD:=}"
: "${E2E_TEST_CMD:=}"
: "${BUILD_CMD:=}"
: "${MIGRATION_CHECK_CMD:=}"
: "${SECURITY_SCAN_CMD:=}"

passed=0
failed=0
skipped=0
app_configured=0

run_check() {
  local name="$1"
  local cmd="$2"
  local is_app="${3:-1}"

  if [[ -z "$cmd" ]]; then
    printf '%-12s SKIP  not configured\n' "$name"
    skipped=$((skipped + 1))
    return 0
  fi

  if [[ "$is_app" == "1" ]]; then
    app_configured=$((app_configured + 1))
  fi

  printf '%-12s RUN   %s\n' "$name" "$cmd"
  if ( cd "$ROOT" && bash -c "$cmd" ); then
    printf '%-12s PASS\n' "$name"
    passed=$((passed + 1))
    return 0
  fi

  printf '%-12s FAIL\n' "$name" >&2
  failed=$((failed + 1))
  return 1
}

printf 'Quality gate — mode: %s\n' "$MODE"
printf 'Project: %s\n\n' "$ROOT"

run_check "docs" "bash scripts/validate-docs.sh" 0

if [[ "$MODE" == "docs" ]]; then
  printf '\n----------------------------------------\n'
  printf 'Passed: %d\n' "$passed"
  printf 'Failed: %d\n' "$failed"
  printf 'Application checks run: 0 (explicit --docs-only mode)\n'
  if ((failed > 0)); then
    printf '\nResult: FAIL\n' >&2
    exit 1
  fi
  printf '\nResult: PASS (documentation only)\n'
  printf 'This does not verify application behavior.\n'
  exit 0
fi

if [[ "$MODE" == "full" ]]; then
  run_check "setup" "$SETUP_CMD"
fi

run_check "format" "$FORMAT_CHECK_CMD"
run_check "lint" "$LINT_CMD"

if [[ "$MODE" == "full" ]]; then
  run_check "typecheck" "$TYPECHECK_CMD"
  run_check "test" "$TEST_CMD"
  run_check "e2e" "$E2E_TEST_CMD"
  run_check "build" "$BUILD_CMD"
  run_check "migrations" "$MIGRATION_CHECK_CMD"
  run_check "security" "$SECURITY_SCAN_CMD"
fi

printf '\n----------------------------------------\n'
printf 'Quality gate summary\n'
printf 'Mode: %s\n' "$MODE"
printf 'Passed: %d\n' "$passed"
printf 'Failed: %d\n' "$failed"
printf 'Skipped: %d\n' "$skipped"
printf 'Application checks run: %d\n' "$app_configured"

if ((failed > 0)); then
  printf '\nResult: FAIL\n' >&2
  exit 1
fi

if ((app_configured == 0)); then
  printf '\nResult: INCOMPLETE — documentation passed; no application check is configured.\n' >&2
  printf 'This is not a pass. Configure .agent/quality.conf or use --docs-only\n' >&2
  printf 'to state explicitly that only documentation was validated.\n' >&2
  exit 2
fi

if ((skipped > 0)); then
  printf '\nResult: PASS (%d application checks passed; %d not configured)\n' "$app_configured" "$skipped"
else
  printf '\nResult: PASS\n'
fi
exit 0
