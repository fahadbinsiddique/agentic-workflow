#!/usr/bin/env bash
# P5 behavioral gate: profile registry, exact install sets, copied validation,
# and copied hook chaining. Uses only the public CLI plus sourced libraries.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=../test-lib.sh
source tests/test-lib.sh
for lib in common validator profiles backup manifest render merge hooks integrations detector journal installer; do
  # shellcheck source=/dev/null
  source "lib/$lib.sh"
done
AI_ROOT="$ROOT"

CLI="$ROOT/bin/agentic-init"
TMP_BASE="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-p5.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_BASE"; }
trap cleanup EXIT
# Never pass the real repository to a mutating action, even when a usage error
# is expected first. AEF-024.
USAGE_TARGET="$TMP_BASE/profile-usage-target"
mkdir -p "$USAGE_TARGET"

SRC_MANIFEST="$(ai_load_source_manifest "$ROOT")"

# --- Registry resolution and consistency -----------------------------------
for profile in minimal core full enterprise; do
  t_eq "$profile" "$(ai_resolve_profile "$profile")" "profile resolves from registry: $profile"
  count="$(ai_profile_entries "$ROOT" "$profile" | wc -l | tr -d ' ')"
  case "$profile" in
    minimal) expected=5 ;;
    core) expected=44 ;;
    full) expected=80 ;;
    enterprise) expected=83 ;;
  esac
  t_eq "$expected" "$count" "profile entry count: $profile"
done
if ai_resolve_profile bogus >/dev/null 2>&1; then
  t_fail "unknown profile is rejected"
else
  t_pass "unknown profile is rejected"
fi
t_true "profile registry cross-checks the source inventory" \
  ai_validate_profiles "$ROOT" "$SRC_MANIFEST"
t_output_has "profiles/*.json PASS" "CLI check reports profile validation" "$CLI" --check
t_status 2 "unknown profile remains a usage error" "$CLI" --profile bogus --dry-run "$USAGE_TARGET"

for larger in core full enterprise; do
  case "$larger" in
    core) smaller=minimal ;;
    full) smaller=core ;;
    enterprise) smaller=full ;;
  esac
  subset_fail=0
  while IFS= read -r dst; do
    [[ -n "$dst" ]] || continue
    if ! ai_profile_destinations "$ROOT" "$larger" | grep -qFx -- "$dst"; then
      fail_msg="$larger omits $dst from $smaller"
      t_fail "$fail_msg"
      subset_fail=$((subset_fail + 1))
    fi
  done < <(ai_profile_destinations "$ROOT" "$smaller")
  if ((subset_fail == 0)); then
    t_pass "profile $smaller is a subset of $larger"
  fi
done

# --- Registry mutation failures --------------------------------------------
FIXTURE="$TMP_BASE/registry-fixture"
mkdir -p "$FIXTURE"
cp -R "$ROOT/." "$FIXTURE/"
restore_profile() {
  cp "$ROOT/profiles/$1.json" "$FIXTURE/profiles/$1.json"
}
replace_line() {
  local file="$1" pattern="$2" replacement="$3"
  awk -v p="$pattern" -v r="$replacement" \
    '{ if (index($0, p) > 0) print r; else print }' "$file" > "$file.tmp" || return 1
  mv "$file.tmp" "$file"
}

t_true "fixture registry validates before mutation" \
  ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json"

: > "$FIXTURE/profiles/minimal.json"
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "empty profile manifest is rejected"
else
  t_pass "empty profile manifest is rejected"
fi
restore_profile minimal

replace_line "$FIXTURE/profiles/full.json" '"id": "full"' '  "id": "wrong",'
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "mismatched profile id is rejected"
else
  t_pass "mismatched profile id is rejected"
fi
restore_profile full

grep -vF '{"entry":"framework/docs/README.md|docs/README.md|owned|raw"}' \
  "$FIXTURE/profiles/core.json" > "$FIXTURE/profiles/core.tmp" &&
  mv "$FIXTURE/profiles/core.tmp" "$FIXTURE/profiles/core.json"
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "profile missing an inventoried entry is rejected"
else
  t_pass "profile missing an inventoried entry is rejected"
fi
restore_profile core

cat > "$FIXTURE/profiles/minimal.json" <<'EOF'
{
  "schema": "1",
  "id": "minimal",
  "label": "Minimal",
  "description": "Mutation fixture",
  "adapters": [],
  "entries": [
    {"entry":"framework/core/AGENTS.md|bogus.txt|owned|raw"}
  ]
}
EOF
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "profile entry absent from the inventory is rejected"
else
  t_pass "profile entry absent from the inventory is rejected"
fi
restore_profile minimal
t_true "fixture registry validates after restoration" \
  ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json"

: > "$FIXTURE/profiles/core.json"
broken_check_output="$(bash "$FIXTURE/bin/agentic-init" --check 2>&1)"
broken_check_rc=$?
t_eq "6" "$broken_check_rc" "CLI check reports a broken default profile as validation failure"
if [[ "$broken_check_output" == *"profiles/core.json"* ]]; then
  t_pass "CLI check names the broken default profile manifest"
else
  t_fail "CLI check names the broken default profile manifest"
fi

broken_target="$TMP_BASE/broken-core-install"
mkdir -p "$broken_target"
broken_install_output="$(bash "$FIXTURE/bin/agentic-init" "$broken_target" --no-hooks 2>&1)"
broken_install_rc=$?
t_eq "6" "$broken_install_rc" "CLI install refuses a broken default profile registry"
if [[ ! -f "$broken_target/.agentic/manifest.json" ]]; then
  t_pass "broken default profile writes no installed manifest"
else
  t_fail "broken default profile writes no installed manifest"
fi
restore_profile core
t_true "fixture registry validates after final restoration" \
  ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json"

# --- Profile adapters metadata is consumed, not inert (AEF-023) -------------
replace_line "$FIXTURE/profiles/full.json" \
  '  "adapters": ["claude-code","kilo-code","opencode"],' \
  '  "adapters": ["claude-code"],'
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "adapters metadata missing a listed adapter is rejected"
else
  t_pass "adapters metadata missing a listed adapter is rejected"
fi
restore_profile full

replace_line "$FIXTURE/profiles/core.json" '  "adapters": [],' \
  '  "adapters": ["opencode"],'
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "adapters metadata naming an uninstalled adapter is rejected"
else
  t_pass "adapters metadata naming an uninstalled adapter is rejected"
fi
restore_profile core

replace_line "$FIXTURE/profiles/full.json" \
  '  "adapters": ["claude-code","kilo-code","opencode"],' \
  '  "adapters": ["bogus-adapter"],'
if ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json" >/dev/null 2>&1; then
  t_fail "unknown adapter metadata is rejected"
else
  t_pass "unknown adapter metadata is rejected"
fi
restore_profile full
t_true "fixture registry validates after metadata restoration" \
  ai_validate_profiles "$FIXTURE" "$FIXTURE/config/manifest.json"

# --- Each profile installs exactly its declared file set -------------------
for profile in minimal core full enterprise; do
  target="$TMP_BASE/install-$profile"
  mkdir -p "$target"
  install_log="$TMP_BASE/install-$profile.log"
  if "$CLI" "$target" --profile "$profile" --no-hooks >"$install_log" 2>&1; then
    t_pass "$profile install succeeds"
  else
    t_fail "$profile install succeeds"
    cat "$install_log" >&2
  fi
  expected="$(ai_profile_destinations "$ROOT" "$profile" | LC_ALL=C sort)"
  actual="$(sed -n 's/.*{"file":"\([^"]*\)".*/\1/p' \
    "$target/.agentic/manifest.json" | cut -d'|' -f1 | LC_ALL=C sort)"
  t_eq "$expected" "$actual" "$profile installs exactly its manifest file set"
  t_eq "$profile" "$(ai_manifest_field "$target" profile)" \
    "$profile install records the profile"
  if grep -Eqi '(curl|wget|npm install|pip install|apt-get install|brew install)' "$install_log"; then
    t_fail "$profile install performs no external install or download"
  else
    t_pass "$profile install performs no external install or download"
  fi

  mkdir -p "$target/scripts"
  cp framework/scripts/validate-docs.sh "$target/scripts/validate-docs.sh"
  chmod +x "$target/scripts/validate-docs.sh"
  validation_output="$(bash "$target/scripts/validate-docs.sh" 2>&1)"
  validation_rc=$?
  t_eq "0" "$validation_rc" "copied validator passes for $profile"
  if [[ "$validation_output" == *"Failures: 0"* ]]; then
    t_pass "copied validator reports zero failures for $profile"
  else
    t_fail "copied validator reports zero failures for $profile"
  fi
  if [[ "$validation_output" == *"installed profile: $profile"* ]]; then
    t_pass "copied validator reports the installed profile: $profile"
  else
    t_fail "copied validator reports the installed profile: $profile"
  fi
done

NO_MANIFEST="$TMP_BASE/no-manifest"
mkdir -p "$NO_MANIFEST/scripts"
cp framework/scripts/validate-docs.sh "$NO_MANIFEST/scripts/validate-docs.sh"
missing_output="$(bash "$NO_MANIFEST/scripts/validate-docs.sh" 2>&1)"
missing_rc=$?
t_eq "1" "$missing_rc" "copied validator fails without an installed manifest"
if [[ "$missing_output" == *".agentic/manifest.json"* ]]; then
  t_pass "missing manifest failure names the manifest path"
else
  t_fail "missing manifest failure names the manifest path"
fi

# --- Installed validator rejects non-spec skill frontmatter values. ---
BAD_SKILL_TARGET="$TMP_BASE/bad-skill-name"
mkdir -p "$BAD_SKILL_TARGET"
t_status 0 "fixture install for invalid skill name" "$CLI" "$BAD_SKILL_TARGET" --no-hooks >/dev/null
t_replace_text "$BAD_SKILL_TARGET/.agents/skills/backend-api/SKILL.md" \
  "name: backend-api" "name: Backend API"
mkdir -p "$BAD_SKILL_TARGET/scripts"
cp framework/scripts/validate-docs.sh "$BAD_SKILL_TARGET/scripts/validate-docs.sh"
bad_skill_output="$(bash "$BAD_SKILL_TARGET/scripts/validate-docs.sh" 2>&1)"
bad_skill_rc=$?
t_eq "1" "$bad_skill_rc" "installed validator fails on a Title Case skill name"
if [[ "$bad_skill_output" == *"skill name must be lowercase kebab-case"* ]]; then
  t_pass "installed validator names the kebab-case rule"
else
  t_fail "installed validator names the kebab-case rule (output: $bad_skill_output)"
fi

# --- Copied hook installer chains instead of replacing ---------------------
HOOK_TARGET="$TMP_BASE/hook-target"
git init -q "$HOOK_TARGET" >/dev/null 2>&1
mkdir -p "$HOOK_TARGET/scripts"
printf '#!/usr/bin/env bash\nprintf "user-hook-first\\n"\n' > "$HOOK_TARGET/.git/hooks/pre-commit"
chmod +x "$HOOK_TARGET/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\nexit 0\n' > "$HOOK_TARGET/.git/hooks/pre-push"
chmod +x "$HOOK_TARGET/.git/hooks/pre-push"
printf '#!/usr/bin/env bash\nexit 0\n' > "$HOOK_TARGET/scripts/quality-gate.sh"
chmod +x "$HOOK_TARGET/scripts/quality-gate.sh"
cp framework/scripts/install-hooks.sh "$HOOK_TARGET/scripts/install-hooks.sh"
chmod +x "$HOOK_TARGET/scripts/install-hooks.sh"

hook_output="$(bash "$HOOK_TARGET/scripts/install-hooks.sh" 2>&1)"
hook_rc=$?
t_eq "0" "$hook_rc" "copied hook installer succeeds"
if grep -qF '# agentic-init:managed-hook-chain' "$HOOK_TARGET/.git/hooks/pre-commit"; then
  t_pass "managed hook marker is present"
else
  t_fail "managed hook marker is present"
fi
if [[ -f "$HOOK_TARGET/.git/hooks/pre-commit.agentic-init-user" ]]; then
  t_pass "existing user hook is preserved in a copy"
else
  t_fail "existing user hook is preserved in a copy"
fi
t_eq "user-hook-first" \
  "$("$HOOK_TARGET/.git/hooks/pre-commit" 2>&1 | head -n 1)" \
  "chained wrapper runs the user hook first"

second_hook_output="$(bash "$HOOK_TARGET/scripts/install-hooks.sh" 2>&1)"
t_eq "0" "$?" "copied hook installer is idempotent"
if [[ "$second_hook_output" == *"Unchanged chained pre-commit"* ]]; then
  t_pass "second hook run does not rewrite the chain"
else
  t_fail "second hook run does not rewrite the chain"
fi

EXTERNAL_HOOK="$TMP_BASE/external-hook"
printf '#!/usr/bin/env bash\necho external target\n' > "$EXTERNAL_HOOK"
chmod +x "$EXTERNAL_HOOK"
rm -f "$HOOK_TARGET/.git/hooks/pre-push" \
  "$HOOK_TARGET/.git/hooks/pre-push.agentic-init-user" \
  "$HOOK_TARGET/.git/hooks/pre-push.agentic-init-framework"
ln -s "$EXTERNAL_HOOK" "$HOOK_TARGET/.git/hooks/pre-push"
symlink_output="$(bash "$HOOK_TARGET/scripts/install-hooks.sh" 2>&1)"
symlink_rc=$?
t_eq "0" "$symlink_rc" "symlinked hook is skipped without failure"
if [[ -L "$HOOK_TARGET/.git/hooks/pre-push" ]]; then
  t_pass "symlinked hook remains a symlink"
else
  t_fail "symlinked hook remains a symlink"
fi
t_eq "$(cat "$EXTERNAL_HOOK")" "$(cat "$HOOK_TARGET/.git/hooks/pre-push")" \
  "external hook target is unchanged"
if [[ -e "$HOOK_TARGET/.git/hooks/pre-push.agentic-init-user" ]]; then
  t_fail "no user copy is created beside a symlinked hook"
else
  t_pass "no user copy is created beside a symlinked hook"
fi

t_summary
