#!/usr/bin/env bash
# Start a new session handoff, archiving the previous one.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SESSIONS="$ROOT/.agent/sessions"
TEMPLATE="$ROOT/.agent/templates/session.md"
HANDOFF="$SESSIONS/HANDOFF.md"
ARCHIVE="$SESSIONS/archive"

usage() {
  cat <<'EOF'
Usage: scripts/new-session.sh "TASK-ID short description"

Archives the current .agent/sessions/HANDOFF.md (unless it is still the blank
template) and creates a new handoff from .agent/templates/session.md.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

title="${1:-}"
if [[ -z "$title" ]]; then
  usage >&2
  exit 1
fi

if [[ ! -f "$TEMPLATE" ]]; then
  printf 'Missing session template: %s\n' "$TEMPLATE" >&2
  exit 1
fi

# Keep the title single-line and safe for awk replacement text.
title="${title//$'\n'/ }"
title="${title//$'\r'/ }"
title="${title//\\/ }"
title="${title//&/and}"
slug="$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-60)"
[[ -n "$slug" ]] || slug="session"

date_value="$(date +%Y-%m-%d)"
stamp="$(date +%Y-%m-%d-%H%M%S)"
branch="N/A"
head="N/A"

if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch="$(git -C "$ROOT" branch --show-current 2>/dev/null || true)"
  [[ -n "$branch" ]] || branch="detached"
  branch="${branch//&/and}"
  head="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || true)"
  [[ -n "$head" ]] || head="no commits"
  head="${head//&/and}"
fi

mkdir -p "$ARCHIVE"

# Always archive an existing handoff. Comparing against template markers is
# fragile: a real handoff can mention the marker in prose and would then be
# silently overwritten.
if [[ -f "$HANDOFF" ]]; then
  archive_file="$ARCHIVE/$stamp-$slug.md"
  cp "$HANDOFF" "$archive_file"
  printf 'Archived previous handoff: %s\n' "$archive_file"
fi

tmp="$SESSIONS/.handoff.$$"
TITLE="$title" DATE_VALUE="$date_value" BRANCH_VALUE="$branch" HEAD_VALUE="$head" awk '
  BEGIN {
    title = ENVIRON["TITLE"]
    date_value = ENVIRON["DATE_VALUE"]
    branch = ENVIRON["BRANCH_VALUE"]
    head = ENVIRON["HEAD_VALUE"]
  }
  {
    line = $0
    sub(/\{\{TITLE\}\}/, title, line)
    sub(/\{\{DATE\}\}/, date_value, line)
    sub(/\{\{BRANCH\}\}/, branch, line)
    sub(/\{\{HEAD\}\}/, head, line)
    if (line !~ /SESSION_TEMPLATE/) print line
  }
' "$TEMPLATE" > "$tmp"

mv "$tmp" "$HANDOFF"
printf 'Created new handoff: %s\n' "$HANDOFF"
printf 'Next: fill the objective, then update the handoff before ending the session.\n'
