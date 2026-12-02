#!/usr/bin/env bash
# P2 CLI contract tests, updated for P3 semantics. Inspection and dry-run are
# real; mutating actions are exercised in the P3 suite.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-cli.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

TARGET="$TMP_BASE/plain-project"
mkdir -p "$TARGET"
SPACE_TARGET="$TMP_BASE/project with spaces"
mkdir -p "$SPACE_TARGET"
snapshot_targets() {
  t_snapshot_tree "$TARGET"
  t_snapshot_tree "$SPACE_TARGET"
}
BEFORE="$(snapshot_targets)"

t_status 0 "--help exits 0" "$CLI" --help
t_output_has "Usage: agentic-init" "help prints usage" "$CLI" --help
t_output_has "Exit codes:" "help documents exit codes" "$CLI" --help
t_status 0 "--help short-circuits an invalid profile" "$CLI" --help --profile bogus

t_status 0 "--version exits 0" "$CLI" --version
t_output_has "agentic-init 0.1.0" "version matches VERSION file" "$CLI" --version
t_status 0 "--version short-circuits an invalid profile" "$CLI" --version --profile bogus

t_status 2 "unknown option is a usage error" "$CLI" --bogus
t_output_has "unknown option" "unknown option is reported" "$CLI" --bogus
t_status 2 "--profile without value is a usage error" "$CLI" --profile
t_status 2 "unknown profile is a usage error" "$CLI" --profile nonsense "$TARGET"
t_status 2 "two target paths are a usage error" "$CLI" "$TARGET" "$SPACE_TARGET"
t_status 2 "--with without value is a usage error" "$CLI" --with
t_status 2 "unknown integration is a usage error" "$CLI" --with bogus "$TARGET"

t_status 2 "--update --check is a usage error" "$CLI" --update --check "$TARGET"
t_output_has "multiple action flags" "conflict is reported" "$CLI" --update --check "$TARGET"
t_status 2 "--check --update is a usage error" "$CLI" --check --update "$TARGET"
t_status 2 "--remove --status is a usage error" "$CLI" --remove --status "$TARGET"
t_status 2 "--dry-run --check is a usage error" "$CLI" --dry-run --check "$TARGET"
t_status 2 "--force --status is a usage error" "$CLI" --force --status "$TARGET"
t_status 2 "--with --check is a usage error" "$CLI" --with graphify --check "$TARGET"
t_status 2 "--list-integrations --status is a usage error" "$CLI" --list-integrations --status

t_status 0 "--check exits 0 on a complete source tree" "$CLI" --check
t_output_has "framework integrity PASS" "check reports PASS" "$CLI" --check
t_output_has "manifests:" "check validates manifests" "$CLI" --check

BROKEN="$TMP_BASE/broken-framework"
mkdir -p "$BROKEN/bin" "$BROKEN/lib" "$BROKEN/framework/core" \
  "$BROKEN/framework/docs" "$BROKEN/tests/structure"
cp -R "$ROOT/bin/." "$BROKEN/bin/"
cp -R "$ROOT/lib/." "$BROKEN/lib/"
cp -R "$ROOT/config" "$BROKEN/config"
cp -R "$ROOT/profiles" "$BROKEN/profiles"
printf '0.1.0-dev\n' > "$BROKEN/VERSION"
: > "$BROKEN/lib/backup.sh"
: > "$BROKEN/framework/core/AGENTS.md"
: > "$BROKEN/framework/docs/AGENT_WORKFLOW.md"
: > "$BROKEN/tests/structure/p1-structure.sh"
chmod +x "$BROKEN/bin/agentic-init"
t_status 6 "--check fails on an incomplete source tree" "$BROKEN/bin/agentic-init" --check
t_output_has "lib/backup.sh" "check names the missing file" "$BROKEN/bin/agentic-init" --check

t_status 0 "--status on a fresh project" "$CLI" --status "$TARGET"
t_output_has "not installed" "status reports not-installed" "$CLI" --status "$TARGET"
t_status 4 "--status on a missing path is preflight failure" "$CLI" --status "$TMP_BASE/absent"

mkdir -p "$TARGET/.agentic"
printf '{"schema": "1", "framework_version": "0.1.0-dev", "profile": "core", "install_date": "2026-11-25", "installed_at": "x", "integrations": [], "files": [{"file":"AGENTS.md|abc|managed|644"}], "hooks": []}\n' > "$TARGET/.agentic/manifest.json"
t_output_has "installed (framework 0.1.0-dev, profile core)" "status reads manifest details" "$CLI" --status "$TARGET"
t_output_has "files=1 hooks=0 integrations=0" "status counts records" "$CLI" --status "$TARGET"
rm -rf "$TARGET/.agentic"

t_status 0 "--list-integrations exits 0" "$CLI" --list-integrations
t_output_has "graphify" "registry lists graphify" "$CLI" --list-integrations
t_output_has "declaration only" "registry declares no auto-install" "$CLI" --list-integrations

t_status 0 "--dry-run exits 0" "$CLI" --dry-run "$TARGET"
t_output_has "Plan:" "dry-run prints a plan" "$CLI" --dry-run "$TARGET"
t_output_has "no files were written" "dry-run disclaims writes" "$CLI" --dry-run "$TARGET"
t_output_has "profile:   core" "dry-run resolves the default profile" "$CLI" --dry-run "$TARGET"
t_output_has "profile:   full" "profile flag is resolved" "$CLI" --dry-run --full "$SPACE_TARGET"
t_output_has "profile:   minimal" "--profile name is resolved" "$CLI" --dry-run --profile minimal "$SPACE_TARGET"

AFTER="$(snapshot_targets)"
t_eq "$BEFORE" "$AFTER" "inspection and dry-run left no filesystem changes"

t_summary
