#!/usr/bin/env bash
# P3 Git hook gate: framework-only install, chaining of existing hooks,
# re-run stability, safe removal, and symlink refusal.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-hooks.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT

init_repo() {
  git init -q "$1" >/dev/null 2>&1
}

hash_of() {
  local digest
  digest="$(t_hash_file "$1")" || return 1
  [[ -n "$digest" ]] || return 1
  printf '%s\n' "$digest"
}

# --- Existing user hook is chained, not replaced. ---
USER_REPO="$TMP_BASE/user-hook-repo"
init_repo "$USER_REPO"
USER_HOOK="$USER_REPO/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\necho user >> "$HOOK_LOG"\n' > "$USER_HOOK"
chmod +x "$USER_HOOK"
cp "$USER_HOOK" "$TMP_BASE/original-user-hook"

t_status 0 "install chains an existing hook" "$CLI" "$USER_REPO" >/dev/null
if cmp -s "$TMP_BASE/original-user-hook" "$USER_HOOK.agentic-init-user"; then
  t_pass "original hook is preserved byte-for-byte"
else
  t_fail "original hook is preserved byte-for-byte"
fi
if [[ -f "$USER_HOOK.agentic-init-framework" && -x "$USER_HOOK.agentic-init-framework" ]]; then
  t_pass "framework hook copy is executable"
else
  t_fail "framework hook copy is executable"
fi
if grep -qF '# agentic-init:managed-hook-chain' "$USER_HOOK"; then
  t_pass "wrapper carries the managed marker"
else
  t_fail "wrapper carries the managed marker"
fi

LOG="$TMP_BASE/hook.log"
: > "$LOG"
printf '#!/usr/bin/env bash\necho framework >> "$HOOK_LOG"\n' > "$USER_HOOK.agentic-init-framework"
chmod +x "$USER_HOOK.agentic-init-framework"
HOOK_LOG="$LOG" "$USER_HOOK" >/dev/null 2>&1
rc=$?
t_eq "0" "$rc" "chained wrapper exits 0 when both hooks succeed"
if grep -q '^user$' "$LOG" && grep -q '^framework$' "$LOG"; then
  t_pass "chained wrapper runs user hook then framework hook"
else
  t_fail "chained wrapper runs user hook then framework hook"
fi

t_status 0 "re-install after hook edit succeeds" "$CLI" "$USER_REPO" >/dev/null
t_eq "$(hash_of "$ROOT/framework/hooks/pre-commit")" \
     "$(hash_of "$USER_HOOK.agentic-init-framework")" \
     "re-install restores the framework hook source"

t_status 0 "remove restores the chained hook" "$CLI" --remove "$USER_REPO" >/dev/null
if cmp -s "$USER_HOOK" "$TMP_BASE/original-user-hook"; then
  t_pass "remove restores the original user hook"
else
  t_fail "remove restores the original user hook"
fi
if [[ -e "$USER_HOOK.agentic-init-framework" || -e "$USER_HOOK.agentic-init-user" ]]; then
  t_fail "remove deletes manager hook copies"
else
  t_pass "remove deletes manager hook copies"
fi

# --- --no-hooks updates carry hook records so removal stays complete. ---
NOHOOK_REPO="$TMP_BASE/no-hook-update-repo"
init_repo "$NOHOOK_REPO"
NH_HOOK="$NOHOOK_REPO/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\nexit 0\n' > "$NH_HOOK"
chmod +x "$NH_HOOK"
cp "$NH_HOOK" "$TMP_BASE/no-hook-original"
t_status 0 "fixture install chains hooks" "$CLI" "$NOHOOK_REPO" >/dev/null
t_status 0 "update --no-hooks succeeds" "$CLI" --update --no-hooks "$NOHOOK_REPO" >/dev/null
t_output_has "hooks=2" "hook records survive --no-hooks update" "$CLI" --status "$NOHOOK_REPO"
t_status 0 "remove after --no-hooks update succeeds" "$CLI" --remove "$NOHOOK_REPO" >/dev/null
if cmp -s "$NH_HOOK" "$TMP_BASE/no-hook-original"; then
  t_pass "--no-hooks update still permits hook restoration"
else
  t_fail "--no-hooks update still permits hook restoration"
fi
if [[ -e "$NH_HOOK.agentic-init-framework" || -e "$NH_HOOK.agentic-init-user" ]]; then
  t_fail "no hook artifacts remain after --no-hooks update and removal"
else
  t_pass "no hook artifacts remain after --no-hooks update and removal"
fi

# --- Framework-only hook is installed and cleanly removed. ---
FRESH_REPO="$TMP_BASE/fresh-repo"
init_repo "$FRESH_REPO"
t_status 0 "install into a Git repo succeeds" "$CLI" "$FRESH_REPO" >/dev/null
t_output_has "hooks=2" "manifest records two hooks" "$CLI" --status "$FRESH_REPO"
t_eq "$(hash_of "$ROOT/framework/hooks/pre-commit")" \
     "$(hash_of "$FRESH_REPO/.git/hooks/pre-commit")" \
     "fresh hook equals the framework source"
if [[ -e "$FRESH_REPO/.git/hooks/pre-commit.agentic-init-user" ]]; then
  t_fail "fresh install creates no user-hook copy"
else
  t_pass "fresh install creates no user-hook copy"
fi
t_status 0 "remove from a Git repo succeeds" "$CLI" --remove "$FRESH_REPO" >/dev/null
if [[ -e "$FRESH_REPO/.git/hooks/pre-commit" ]]; then
  t_fail "framework-only hook is removed"
else
  t_pass "framework-only hook is removed"
fi

# --- Symlinked hooks are skipped rather than followed or replaced. ---
SYM_REPO="$TMP_BASE/symlink-repo"
init_repo "$SYM_REPO"
printf '#!/usr/bin/env bash\nexit 0\n' > "$TMP_BASE/outside-hook"
chmod +x "$TMP_BASE/outside-hook"
ln -s "$TMP_BASE/outside-hook" "$SYM_REPO/.git/hooks/pre-commit"
t_status 0 "install skips a symlinked hook" "$CLI" "$SYM_REPO" >/dev/null
if [[ -L "$SYM_REPO/.git/hooks/pre-commit" ]]; then
  t_pass "symlinked hook remains a symlink"
else
  t_fail "symlinked hook remains a symlink"
fi
if [[ -e "$SYM_REPO/.git/hooks/pre-commit.agentic-init-framework" ]]; then
  t_fail "no framework copy is installed beside a symlink"
else
  t_pass "no framework copy is installed beside a symlink"
fi

# --- A chained hook replaced by a symlink is skipped on removal. ---
SYM_REMOVE_REPO="$TMP_BASE/symlink-remove-repo"
init_repo "$SYM_REMOVE_REPO"
SR_HOOK="$SYM_REMOVE_REPO/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\necho original-user\n' > "$SR_HOOK"
chmod +x "$SR_HOOK"
t_status 0 "fixture install chains the hook" "$CLI" "$SYM_REMOVE_REPO" >/dev/null
rm -f "$SR_HOOK"
ln -s "$TMP_BASE/outside-hook" "$SR_HOOK"
t_status 0 "remove skips a symlinked hook" "$CLI" --remove "$SYM_REMOVE_REPO" >/dev/null
if [[ -L "$SR_HOOK" ]]; then
  t_pass "symlinked hook survives removal"
else
  t_fail "symlinked hook survives removal"
fi
if [[ "$(readlink "$SR_HOOK")" == "$TMP_BASE/outside-hook" ]]; then
  t_pass "symlink target is unchanged"
else
  t_fail "symlink target is unchanged"
fi
if grep -q 'original-user' "$TMP_BASE/outside-hook"; then
  t_fail "external hook target was not overwritten"
else
  t_pass "external hook target was not overwritten"
fi

# --- Non-Git targets remain installable with zero hooks. ---
PLAIN="$TMP_BASE/plain-project"
mkdir -p "$PLAIN"
t_status 0 "non-Git target installs without --no-hooks" "$CLI" "$PLAIN" >/dev/null
t_output_has "hooks=0" "non-Git target records no hooks" "$CLI" --status "$PLAIN"

t_summary
