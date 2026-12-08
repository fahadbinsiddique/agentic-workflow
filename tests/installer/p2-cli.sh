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

# The interactive funnel must never hang a non-TTY test run. Close stdin for
# every --activate-skills invocation, including the usage-error cases.
t_status_closed_stdin() {
  local expected="$1" label="$2"; shift 2
  local output rc
  output="$("$@" < /dev/null 2>&1)"
  rc=$?
  if [[ "$rc" -eq "$expected" ]]; then
    t_pass "$label"
  else
    t_fail "$label (expected exit $expected, got $rc; output: $output)"
  fi
}

t_output_has_closed_stdin() {
  local needle="$1" label="$2"; shift 2
  local output
  output="$("$@" < /dev/null 2>&1)"
  if [[ "$output" == *"$needle"* ]]; then
    t_pass "$label"
  else
    t_fail "$label (missing '$needle'; output: $output)"
  fi
}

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

# --- Missing, empty, and flag-like option values are usage errors. ---
t_status 2 "--profile followed by a flag is a usage error" "$CLI" --profile --dry-run "$TARGET"
t_output_has "--profile requires a value" "missing --profile value is named" "$CLI" --profile --dry-run "$TARGET"
t_status 2 "--profile with an empty value is a usage error" "$CLI" --profile "" "$TARGET"
t_status 2 "--profile with a whitespace-only value is a usage error" "$CLI" --profile "   " "$TARGET"
t_status 2 "--with followed by a flag is a usage error" "$CLI" --with --check
t_output_has "--with requires an integration id" "missing --with value is named" "$CLI" --with --check
t_status 2 "--skills followed by a flag is a usage error" "$CLI" --skills --check
t_output_has "--skills requires a comma-separated list of skill ids" "missing --skills value is named" "$CLI" --skills --check
t_status 2 "--skills with an empty value is a usage error" "$CLI" --skills "" "$TARGET"
t_status 2 "--skills with an empty CSV field is a usage error" "$CLI" --skills "backend-api,,debugging" "$TARGET"
t_status 2 "--skills with a trailing comma is a usage error" "$CLI" --skills "backend-api," "$TARGET"
t_status 2 "--skills with a whitespace-only CSV field is a usage error" \
  "$CLI" --skills "backend-api, ,debugging" "$TARGET"
t_status 2 "--skills does not pathname-expand a glob token" "$CLI" --skills "*" "$TARGET"
t_output_has "unknown skill: *" "glob-like skill id reaches validation literally" "$CLI" --skills "*" "$TARGET"
t_status 0 "--skills accepts whitespace after commas" "$CLI" --skills "backend-api, debugging" --dry-run --no-hooks "$TARGET"
t_status 0 "--skills trims whitespace around ids" "$CLI" --skills " backend-api , debugging " --dry-run --no-hooks "$TARGET"

# --- Empty, duplicate, flag-like, and non-canonical targets are handled. ---
t_status 2 "empty positional target is a usage error" "$CLI" "" --dry-run
t_output_has "target path must not be empty" "empty target is named" "$CLI" "" --dry-run
t_status 2 "whitespace-only positional target is a usage error" "$CLI" "   " --dry-run
t_status 2 "--target without a value is a usage error" "$CLI" --target
t_output_has "--target requires a value" "missing --target value is named" "$CLI" --target
t_status 2 "--target followed by a flag is a usage error" "$CLI" --target --dry-run
t_status 2 "--target with an empty value is a usage error" "$CLI" --target ""
t_status 2 "--target with a whitespace-only value is a usage error" "$CLI" --target "   "
t_status 2 "positional and --target are rejected together" "$CLI" "$TARGET" --target "$SPACE_TARGET"
t_status 2 "repeated --target is rejected" "$CLI" --target "$TARGET" --target "$SPACE_TARGET"
t_status 2 "flag-like positional --bad-flag is rejected" "$CLI" --bad-flag
t_output_has "unknown option" "flag-like --bad-flag is named" "$CLI" --bad-flag
t_status 2 "flag-like positional -x is rejected" "$CLI" -x

t_status 0 "--target accepts a valid target" "$CLI" --target "$TARGET" --dry-run --no-hooks
t_output_has "target:    $TARGET" "--target is used as the plan target" "$CLI" --target "$TARGET" --dry-run --no-hooks
t_status 0 "trailing slashes are normalized" "$CLI" "$TARGET///" --dry-run --no-hooks
t_output_has "target:    $TARGET" "trailing-slash target is canonicalized" "$CLI" "$TARGET///" --dry-run --no-hooks
t_status 0 "relative target is resolved from the caller directory" \
  bash -c 'cd "$1" && shift && "$@"' _ "$TMP_BASE" "$CLI" "plain-project" --dry-run --no-hooks
DASH_TARGET="$TMP_BASE/--dash-target"
mkdir -p "$DASH_TARGET"
t_status 0 "dash-prefixed target after -- is accepted" \
  bash -c 'cd "$1" && shift && "$@"' _ "$TMP_BASE" "$CLI" --dry-run --no-hooks -- --dash-target
t_false "dash-prefixed dry-run creates no state directory" test -e "$DASH_TARGET/.agentic"

# --- Existing-target preflight is enforced for every mutating/read-only mode. ---
MISSING="$TMP_BASE/missing-target"
t_status 4 "fresh install on a missing target fails preflight" "$CLI" "$MISSING" --no-hooks
t_status 4 "dry-run on a missing target fails preflight" "$CLI" "$MISSING" --dry-run --no-hooks
t_status 4 "update on a missing target fails preflight" "$CLI" --update "$MISSING"
t_status 4 "remove on a missing target fails preflight" "$CLI" --remove "$MISSING"
t_status 4 "recover on a missing target fails preflight" "$CLI" --recover "$MISSING"
t_status 4 "detect on a missing target fails preflight" "$CLI" --detect "$MISSING"
t_status_closed_stdin 4 "activate-skills on a missing target fails preflight" "$CLI" --activate-skills "$MISSING"
t_false "missing target is not created" test -e "$MISSING"
MISSING_PARENT="$TMP_BASE/no-such-parent/child"
t_status 4 "fresh install with a missing parent fails preflight" "$CLI" "$MISSING_PARENT" --no-hooks
t_false "missing parent is not created" test -e "$TMP_BASE/no-such-parent"

# --- Install modifiers are rejected for every inspection action. ---
t_status 2 "--check rejects --dry-run" "$CLI" --check --dry-run
t_status 2 "--check rejects --force" "$CLI" --check --force
t_status 2 "--check rejects --with" "$CLI" --check --with graphify
t_status 2 "--check rejects --skills" "$CLI" --check --skills backend-api
t_status 2 "--check rejects --clear-integrations" "$CLI" --check --clear-integrations
t_status 2 "--check rejects --no-hooks" "$CLI" --check --no-hooks
t_status 2 "--check rejects a profile selector" "$CLI" --check --profile full
t_status 2 "--status rejects --skills" "$CLI" --status "$TARGET" --skills debugging
t_status 2 "--detect rejects --dry-run" "$CLI" --detect "$TARGET" --dry-run
t_status 2 "--list-integrations rejects --with" "$CLI" --list-integrations --with graphify
t_status 2 "--list-skills rejects --skills" "$CLI" --list-skills --skills backend-api
t_status 2 "--list-skills rejects --force" "$CLI" --list-skills --force
t_status 2 "--list-skills rejects a profile selector" "$CLI" --list-skills --core
t_status_closed_stdin 2 "--activate-skills rejects --skills" "$CLI" --activate-skills "$TARGET" --skills backend-api
t_status_closed_stdin 2 "--activate-skills rejects --dry-run" "$CLI" --activate-skills "$TARGET" --dry-run
t_output_has "install modifiers cannot be combined" "inspection guard is explicit" \
  "$CLI" --check --skills backend-api
t_output_has "--skills" "inspection guard names --skills" "$CLI" --check --skills backend-api
t_output_has "--list-skills" "inspection guard names --list-skills" \
  "$CLI" --list-skills --skills backend-api

# --- --recover accepts no install modifiers because it ignores them. ---
for recover_modifier in --dry-run --force --no-hooks --clear-integrations; do
  t_status 2 "--recover rejects $recover_modifier" "$CLI" --recover "$recover_modifier" "$TARGET"
done
t_status 2 "--recover rejects --with" "$CLI" --recover --with graphify "$TARGET"
t_status 2 "--recover rejects --skills" "$CLI" --recover --skills backend-api "$TARGET"
t_status 2 "--recover rejects a profile selector" "$CLI" --recover --profile full "$TARGET"
t_output_has "--recover cannot be combined" "recover modifier rejection is explicit" \
  "$CLI" --recover --dry-run "$TARGET"

# --- Read-only actions leave the target byte-identical. ---
READONLY="$TMP_BASE/readonly-target"
mkdir -p "$READONLY"
READONLY_BEFORE="$(t_snapshot_tree "$READONLY")"
t_status 0 "--status is read-only" "$CLI" --status "$READONLY"
t_status 0 "--detect is read-only" "$CLI" --detect "$READONLY"
t_status 0 "--list-integrations is read-only" "$CLI" --list-integrations
t_status 0 "--list-skills is read-only" "$CLI" --list-skills
t_status_closed_stdin 0 "--activate-skills non-interactive is read-only" \
  "$CLI" --activate-skills "$READONLY"
t_status 0 "--check is read-only" "$CLI" --check
t_eq "$READONLY_BEFORE" "$(t_snapshot_tree "$READONLY")" \
  "read-only actions leave the target unchanged"
t_false "read-only actions create no state directory" test -e "$READONLY/.agentic"

# --- A full-modifier dry-run performs no mutation. ---
DRY_ALL="$TMP_BASE/dry-all"
mkdir -p "$DRY_ALL"
DRY_ALL_BEFORE="$(t_snapshot_tree "$DRY_ALL")"
t_status 0 "dry-run with all install modifiers exits 0" \
  "$CLI" "$DRY_ALL" --dry-run --force --with graphify --skills backend-api --profile full --no-hooks
t_eq "$DRY_ALL_BEFORE" "$(t_snapshot_tree "$DRY_ALL")" \
  "full-modifier dry-run leaves the target unchanged"
t_false "full-modifier dry-run creates no state directory" test -e "$DRY_ALL/.agentic"
t_status 0 "dry-run with --clear-integrations exits 0" \
  "$CLI" "$DRY_ALL" --dry-run --clear-integrations --no-hooks
t_eq "$DRY_ALL_BEFORE" "$(t_snapshot_tree "$DRY_ALL")" \
  "--clear-integrations dry-run leaves the target unchanged"

# --- Paths with spaces and shell metacharacters work end to end. ---
SPECIAL_TARGET="$TMP_BASE/special \$[]*? 'quoted' target"
mkdir -p "$SPECIAL_TARGET"
SPECIAL_BEFORE="$(t_snapshot_tree "$SPECIAL_TARGET")"
t_status 0 "special-character target dry-run exits 0" \
  "$CLI" "$SPECIAL_TARGET" --dry-run --profile minimal --no-hooks
t_eq "$SPECIAL_BEFORE" "$(t_snapshot_tree "$SPECIAL_TARGET")" \
  "special-character dry-run leaves the target unchanged"
t_false "special-character dry-run creates no state directory" \
  test -e "$SPECIAL_TARGET/.agentic"
t_status 0 "special-character target install exits 0" \
  "$CLI" "$SPECIAL_TARGET" --profile minimal --no-hooks
t_true "special-character target receives a manifest" \
  test -f "$SPECIAL_TARGET/.agentic/manifest.json"
t_status 0 "special-character target status exits 0" "$CLI" --status "$SPECIAL_TARGET"
t_status 0 "special-character target status works through --target" \
  "$CLI" --target "$SPECIAL_TARGET" --status
t_status 0 "special-character target remove dry-run exits 0" \
  "$CLI" --remove --dry-run "$SPECIAL_TARGET"
t_status 0 "special-character target remove exits 0" "$CLI" --remove "$SPECIAL_TARGET"
t_false "special-character target manifest is removed" \
  test -f "$SPECIAL_TARGET/.agentic/manifest.json"

# --- AEF-019: hard and soft dry-run conflicts use distinct wording. ---
HARD_TARGET="$TMP_BASE/hard-wording"
HARD_OUTSIDE="$TMP_BASE/hard-wording-outside"
mkdir -p "$HARD_TARGET" "$HARD_OUTSIDE"
ln -s "$HARD_OUTSIDE" "$HARD_TARGET/docs"
HARD_BEFORE="$(t_snapshot_tree "$HARD_TARGET")"
HARD_OUTSIDE_BEFORE="$(t_snapshot_tree "$HARD_OUTSIDE")"
HARD_LOG="$TMP_BASE/hard-wording.out"
"$CLI" "$HARD_TARGET" --profile minimal --dry-run --force --no-hooks >"$HARD_LOG" 2>&1
t_eq 5 "$?" "hard conflict dry-run with --force exits 5"
t_file_has "$HARD_LOG" "hard conflicts detected" "hard conflict wording is explicit"
t_file_has "$HARD_LOG" "cannot bypass" "hard conflict says --force cannot bypass"
t_eq "$HARD_BEFORE" "$(t_snapshot_tree "$HARD_TARGET")" \
  "hard conflict dry-run leaves the target unchanged"
t_eq "$HARD_OUTSIDE_BEFORE" "$(t_snapshot_tree "$HARD_OUTSIDE")" \
  "hard conflict dry-run leaves the outside directory unchanged"

# The warning names the action that would exit 5; update must not say install.
UPDATE_HARD="$TMP_BASE/update-hard-wording"
UPDATE_HARD_OUTSIDE="$TMP_BASE/update-hard-wording-outside"
mkdir -p "$UPDATE_HARD" "$UPDATE_HARD_OUTSIDE"
t_status 0 "update-hard fixture install" "$CLI" "$UPDATE_HARD" --profile minimal --no-hooks
rm -rf "$UPDATE_HARD/docs"
ln -s "$UPDATE_HARD_OUTSIDE" "$UPDATE_HARD/docs"
UPDATE_HARD_BEFORE="$(t_snapshot_tree "$UPDATE_HARD")"
UPDATE_HARD_LOG="$TMP_BASE/update-hard-wording.out"
"$CLI" --update --dry-run --force "$UPDATE_HARD" >"$UPDATE_HARD_LOG" 2>&1
t_eq 5 "$?" "update hard conflict dry-run with --force exits 5"
t_file_has "$UPDATE_HARD_LOG" "hard conflicts detected" \
  "update hard conflict wording is explicit"
t_file_has "$UPDATE_HARD_LOG" "update would exit 5" \
  "update hard conflict names the update action"
t_file_has "$UPDATE_HARD_LOG" "cannot bypass" \
  "update hard conflict says --force cannot bypass"
t_eq "$UPDATE_HARD_BEFORE" "$(t_snapshot_tree "$UPDATE_HARD")" \
  "update hard conflict dry-run leaves the target unchanged"

SOFT_TARGET="$TMP_BASE/soft-wording"
mkdir -p "$SOFT_TARGET"
t_status 0 "soft-conflict fixture install" "$CLI" "$SOFT_TARGET" --profile minimal --no-hooks
printf 'LOCAL EDIT\n' >> "$SOFT_TARGET/docs/TASKS.md"
SOFT_BEFORE="$(t_snapshot_tree "$SOFT_TARGET")"
SOFT_LOG="$TMP_BASE/soft-wording.out"
"$CLI" "$SOFT_TARGET" --profile minimal --dry-run --no-hooks >"$SOFT_LOG" 2>&1
t_eq 5 "$?" "soft conflict dry-run exits 5"
t_file_has "$SOFT_LOG" "without --force" "soft conflict mentions --force"
t_file_lacks "$SOFT_LOG" "cannot bypass" "soft conflict does not claim a hard conflict"
t_eq "$SOFT_BEFORE" "$(t_snapshot_tree "$SOFT_TARGET")" \
  "soft conflict dry-run leaves the target unchanged"
SOFT_FORCE_LOG="$TMP_BASE/soft-wording-force.out"
"$CLI" "$SOFT_TARGET" --profile minimal --dry-run --force --no-hooks >"$SOFT_FORCE_LOG" 2>&1
t_eq 0 "$?" "soft conflict dry-run is resolved by --force"
t_eq "$SOFT_BEFORE" "$(t_snapshot_tree "$SOFT_TARGET")" \
  "forced soft-conflict dry-run leaves the target unchanged"

# A final-file symlink is a soft conflict that --force still cannot resolve.
SOFT_SYMLINK="$TMP_BASE/soft-symlink-wording"
mkdir -p "$SOFT_SYMLINK"
t_status 0 "soft-symlink fixture install" "$CLI" "$SOFT_SYMLINK" --profile minimal --no-hooks
rm -f "$SOFT_SYMLINK/docs/TASKS.md"
ln -s "$TMP_BASE/soft-symlink-outside" "$SOFT_SYMLINK/docs/TASKS.md"
SOFT_SYMLINK_BEFORE="$(t_snapshot_tree "$SOFT_SYMLINK")"
SOFT_SYMLINK_LOG="$TMP_BASE/soft-symlink-wording.out"
"$CLI" "$SOFT_SYMLINK" --profile minimal --dry-run --force --no-hooks >"$SOFT_SYMLINK_LOG" 2>&1
t_eq 5 "$?" "unresolvable soft conflict still exits 5 with --force"
t_file_has "$SOFT_SYMLINK_LOG" "conflicts remain that --force cannot resolve" \
  "unresolvable soft conflict names --force limits"
t_eq "$SOFT_SYMLINK_BEFORE" "$(t_snapshot_tree "$SOFT_SYMLINK")" \
  "unresolvable soft conflict dry-run leaves the target unchanged"

# Remove dry-run must use the same hard/soft distinction as install/update.
REMOVE_HARD="$TMP_BASE/remove-hard-wording"
REMOVE_HARD_OUTSIDE="$TMP_BASE/remove-hard-wording-outside"
mkdir -p "$REMOVE_HARD" "$REMOVE_HARD_OUTSIDE"
t_status 0 "remove-hard fixture install" "$CLI" "$REMOVE_HARD" --profile minimal --no-hooks
rm -f "$REMOVE_HARD/docs/TASKS.md"
ln -s "$REMOVE_HARD_OUTSIDE/TASKS.md" "$REMOVE_HARD/docs/TASKS.md"
REMOVE_HARD_BEFORE="$(t_snapshot_tree "$REMOVE_HARD")"
REMOVE_HARD_LOG="$TMP_BASE/remove-hard-wording.out"
"$CLI" --remove --dry-run --force "$REMOVE_HARD" >"$REMOVE_HARD_LOG" 2>&1
t_eq 5 "$?" "remove hard conflict dry-run with --force exits 5"
t_file_has "$REMOVE_HARD_LOG" "hard conflicts detected" \
  "remove hard conflict wording is explicit"
t_file_has "$REMOVE_HARD_LOG" "cannot bypass" \
  "remove hard conflict says --force cannot bypass"
t_eq "$REMOVE_HARD_BEFORE" "$(t_snapshot_tree "$REMOVE_HARD")" \
  "remove hard conflict dry-run leaves the target unchanged"

REMOVE_SOFT="$TMP_BASE/remove-soft-wording"
mkdir -p "$REMOVE_SOFT"
t_status 0 "remove-soft fixture install" "$CLI" "$REMOVE_SOFT" --profile minimal --no-hooks
printf 'LOCAL EDIT\n' >> "$REMOVE_SOFT/docs/TASKS.md"
REMOVE_SOFT_BEFORE="$(t_snapshot_tree "$REMOVE_SOFT")"
REMOVE_SOFT_LOG="$TMP_BASE/remove-soft-wording.out"
"$CLI" --remove --dry-run "$REMOVE_SOFT" >"$REMOVE_SOFT_LOG" 2>&1
t_eq 5 "$?" "remove soft conflict dry-run exits 5"
t_file_has "$REMOVE_SOFT_LOG" "without --force" \
  "remove soft conflict mentions --force"
t_file_lacks "$REMOVE_SOFT_LOG" "cannot bypass" \
  "remove soft conflict does not claim a hard conflict"
t_eq "$REMOVE_SOFT_BEFORE" "$(t_snapshot_tree "$REMOVE_SOFT")" \
  "remove soft conflict dry-run leaves the target unchanged"
REMOVE_SOFT_FORCE_LOG="$TMP_BASE/remove-soft-wording-force.out"
"$CLI" --remove --dry-run --force "$REMOVE_SOFT" >"$REMOVE_SOFT_FORCE_LOG" 2>&1
t_eq 0 "$?" "remove soft conflict dry-run is resolved by --force"
t_eq "$REMOVE_SOFT_BEFORE" "$(t_snapshot_tree "$REMOVE_SOFT")" \
  "forced remove soft-conflict dry-run leaves the target unchanged"

# --- AEF-024: help/list wording and short-circuit order are accurate. ---
t_output_has "List available skills and selection usage" \
  "help does not claim unprinted activation conditions" "$CLI" --help
t_output_has "--target PATH" "help documents --target" "$CLI" --help
t_output_has "exit as soon as they are parsed" "help documents short-circuit order" "$CLI" --help
t_output_has "Available skills" "--list-skills prints its available-skills header" "$CLI" --list-skills
t_output_has "Select skills with" "--list-skills prints selection usage" "$CLI" --list-skills
t_status 0 "--help before an invalid profile exits 0" "$CLI" --help --profile bogus
t_status 0 "--version before an invalid profile exits 0" "$CLI" --version --profile bogus
t_status 2 "unknown option before --help is still an error" "$CLI" --bogus --help
t_status 0 "--help ignores a later unknown option" "$CLI" --help --bogus
t_status 2 "unknown option before --version is still an error" "$CLI" --bogus --version
t_status 0 "--version ignores a later unknown option" "$CLI" --version --bogus

# --- AEF-007: --activate-skills preflight rejects invalid targets without writes. ---
ACT_MISSING="$TMP_BASE/activate-missing"
t_status_closed_stdin 4 "--activate-skills missing target exits 4" \
  "$CLI" --activate-skills "$ACT_MISSING"
t_false "--activate-skills missing target creates nothing" test -e "$ACT_MISSING"
ACT_FILE="$TMP_BASE/activate-file"
printf 'not a directory\n' > "$ACT_FILE"
t_status_closed_stdin 4 "--activate-skills non-directory target exits 4" \
  "$CLI" --activate-skills "$ACT_FILE"
if [[ "$(id -u)" -eq 0 ]]; then
  printf 'SKIP: activate-skills unwritable-target check requires a non-root user\n'
else
  ACT_UNWRITABLE="$TMP_BASE/activate-unwritable"
  mkdir -p "$ACT_UNWRITABLE"
  printf 'KEEP\n' > "$ACT_UNWRITABLE/keep.txt"
  chmod 500 "$ACT_UNWRITABLE"
  ACT_UNWRITABLE_BEFORE="$(t_snapshot_tree "$ACT_UNWRITABLE")"
  t_status_closed_stdin 4 "--activate-skills unwritable target exits 4" \
    "$CLI" --activate-skills "$ACT_UNWRITABLE"
  t_eq "$ACT_UNWRITABLE_BEFORE" "$(t_snapshot_tree "$ACT_UNWRITABLE")" \
    "--activate-skills unwritable target is unchanged"
  t_false "--activate-skills unwritable target receives no state" \
    test -e "$ACT_UNWRITABLE/.agentic"
  chmod 700 "$ACT_UNWRITABLE"
fi
ACT_VALID="$TMP_BASE/activate-valid"
mkdir -p "$ACT_VALID"
ACT_VALID_BEFORE="$(t_snapshot_tree "$ACT_VALID")"
t_status_closed_stdin 0 "--activate-skills non-interactive valid target exits 0" \
  "$CLI" --activate-skills "$ACT_VALID"
t_output_has_closed_stdin "non-interactive" \
  "--activate-skills non-interactive mode is reported" "$CLI" --activate-skills "$ACT_VALID"
t_eq "$ACT_VALID_BEFORE" "$(t_snapshot_tree "$ACT_VALID")" \
  "--activate-skills non-interactive leaves the target unchanged"
t_false "--activate-skills non-interactive creates no state directory" \
  test -e "$ACT_VALID/.agentic"

AFTER="$(snapshot_targets)"
t_eq "$BEFORE" "$AFTER" "inspection and dry-run left no filesystem changes"

t_summary
