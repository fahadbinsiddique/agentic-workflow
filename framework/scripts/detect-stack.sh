#!/usr/bin/env bash
# Read-only compatibility wrapper around `agentic-init --detect`.
# Detection rules live only in config/detection.json and lib/detector.sh; this
# script intentionally contains no hardcoded stack list (AEF-012).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)" || exit 1
CLI="${AGENTIC_INIT:-agentic-init}"

if ! command -v "$CLI" >/dev/null 2>&1; then
  printf 'detect-stack.sh: %s is not on PATH.\n' "$CLI" >&2
  printf 'Install the CLI, or run from the framework checkout:\n' >&2
  printf '  bash bin/agentic-init --detect %s\n' "$ROOT" >&2
  printf 'This wrapper contains no detection rules of its own.\n' >&2
  exit 127
fi

exec "$CLI" --detect "$ROOT"
