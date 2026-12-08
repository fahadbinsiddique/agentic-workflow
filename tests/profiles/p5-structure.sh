#!/usr/bin/env bash
# P5 structural gate: explicit profile manifests, profile library, and
# profile-aware copied scripts. Zero external dependencies.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

pass_count=0
fail_count=0
pass() { printf '[PASS] %s\n' "$*"; pass_count=$((pass_count + 1)); }
fail() { printf '[FAIL] %s\n' "$*" >&2; fail_count=$((fail_count + 1)); }

required_files=(
  lib/profiles.sh
  profiles/minimal.json profiles/core.json profiles/full.json profiles/enterprise.json
  tests/profiles/p5-structure.sh tests/profiles/p5-profiles.sh
)
missing=0
for file in ${required_files[@]+"${required_files[@]}"}; do
  [[ -s "$file" ]] || { fail "missing or empty: $file"; missing=$((missing + 1)); }
done
((missing == 0)) && pass "profile files present (${#required_files[@]})"

for profile in minimal core full enterprise; do
  file="profiles/$profile.json"
  [[ -s "$file" ]] || continue
  ok=1
  grep -q '"schema": "1"' "$file" || ok=0
  grep -qF "\"id\": \"$profile\"" "$file" || ok=0
  grep -q '^  "label": "[^"]*"' "$file" || ok=0
  grep -q '^  "description": "[^"]*"' "$file" || ok=0
  grep -q '^  "adapters": ' "$file" || ok=0
  grep -q '^  "entries": \[' "$file" || ok=0
  count="$(grep -c '{"entry":' "$file" || true)"
  [[ "$count" -gt 0 ]] || ok=0
  if [[ "$ok" == "1" ]]; then
    pass "$profile manifest has valid metadata and $count entries"
  else
    fail "$profile manifest is incomplete"
  fi
done

expected_counts="minimal:5 core:44 full:80 enterprise:83"
count_fail=0
for item in $expected_counts; do
  profile="${item%%:*}"
  expected="${item##*:}"
  actual="$(grep -c '{"entry":' "profiles/$profile.json" || true)"
  if [[ "$actual" == "$expected" ]]; then
    pass "$profile declares the expected entry count ($expected)"
  else
    fail "$profile entry count: expected $expected, got $actual"
    count_fail=$((count_fail + 1))
  fi
done
((count_fail == 0)) && pass "profile entry counts are stable"

wiring_fail=0
check_has() {
  local needle="$1" file="$2" label="$3"
  if grep -qF "$needle" "$file"; then
    pass "$label"
  else
    fail "$label"
    wiring_fail=$((wiring_fail + 1))
  fi
}
check_lacks() {
  local needle="$1" file="$2" label="$3"
  if grep -qF "$needle" "$file"; then
    fail "$label"
    wiring_fail=$((wiring_fail + 1))
  else
    pass "$label"
  fi
}

check_has "profiles" bin/agentic-init "CLI loads the profile library"
check_has "ai_validate_profiles" bin/agentic-init "CLI check validates profiles"
check_has "ai_profile_entries" lib/manifest.sh "manifest reader delegates to profiles"
check_lacks "ai_resolve_profile()" lib/installer.sh "profile resolution left the installer"
check_lacks "required_files=(" framework/scripts/validate-docs.sh "copied validator has no static required-file list"
check_has '"profile": "' framework/scripts/validate-docs.sh "copied validator reads the installed profile"
check_has 'agentic-init:managed-hook-chain' framework/scripts/install-hooks.sh "copied hook installer uses the managed marker"
check_has 'agentic-init-user' framework/scripts/install-hooks.sh "copied hook installer preserves user hooks"
# A hardcoded suite list can silently stop discovering new tests. Reject any
# literal tests/<dir>/<suite>.sh path in the runner; discovery must be dynamic.
# The pattern allows unusual but valid path characters (+, @, spaces, .SH) and
# excludes the legitimate tests/*/*.sh glob, the tests/<dir>/<suite>.sh
# placeholder, and one-level paths such as tests/run-tests.sh.
suite_path_re='tests/[^/|*<>]+/[^/|*<>]+\.sh'
suite_path_match() {
  grep -inE "$suite_path_re" "$1"
}
hardcoded_rc=0
hardcoded_suites="$(suite_path_match tests/run-tests.sh 2>&1)" || hardcoded_rc=$?
if (( hardcoded_rc == 0 )); then
  fail "runner hardcodes suite path(s): $hardcoded_suites"
  wiring_fail=$((wiring_fail + 1))
elif (( hardcoded_rc == 1 )); then
  pass "runner has no hardcoded suite paths"
else
  fail "cannot inspect tests/run-tests.sh for hardcoded suite paths (grep exit $hardcoded_rc: $hardcoded_suites)"
  wiring_fail=$((wiring_fail + 1))
fi

# Self-test the guard pattern on fixed samples so a future weakening is caught
# even while the real runner remains clean.
probe_dir=""
probe_dir="$(mktemp -d "${TMPDIR:-/tmp}/aef-suite-path.XXXXXX")" || {
  fail "cannot create hardcoded-suite guard probe directory"
  wiring_fail=$((wiring_fail + 1))
}
if [[ -n "$probe_dir" ]]; then
  trap 'rm -rf "$probe_dir"' EXIT
  probe_file="$probe_dir/probe.txt"
  for sample in \
    'tests/alpha/one.sh' \
    'tests/alpha/one+extra.sh' \
    'tests/alpha/one@extra.sh' \
    'tests/alpha/one extra.sh' \
    'tests/Alpha/One.SH'; do
    printf '%s\n' "$sample" > "$probe_file"
    probe_rc=0
    suite_path_match "$probe_file" >/dev/null 2>&1 || probe_rc=$?
    if (( probe_rc == 0 )); then
      pass "hardcoded-suite guard catches: $sample"
    else
      fail "hardcoded-suite guard misses: $sample"
      wiring_fail=$((wiring_fail + 1))
    fi
  done
  for sample in \
    'tests/*/*.sh' \
    'tests/<dir>/<suite>.sh' \
    'tests/run-tests.sh' \
    'tests/test-lib.sh|tests/run-tests.sh'; do
    printf '%s\n' "$sample" > "$probe_file"
    probe_rc=0
    suite_path_match "$probe_file" >/dev/null 2>&1 || probe_rc=$?
    if (( probe_rc == 1 )); then
      pass "hardcoded-suite guard ignores: $sample"
    else
      fail "hardcoded-suite guard falsely matches: $sample"
      wiring_fail=$((wiring_fail + 1))
    fi
  done
fi
runner_list="$(bash tests/run-tests.sh --list 2>/dev/null)"
for suite in tests/profiles/p5-structure.sh tests/profiles/p5-profiles.sh; do
  if [[ "$runner_list" == *"$suite"* ]]; then
    pass "runner discovers $suite"
  else
    fail "runner does not discover $suite"
    wiring_fail=$((wiring_fail + 1))
  fi
done

if grep -nE '\b(curl|wget|npm install|pip install|apt-get install|brew install)\b' \
    bin/agentic-init lib/*.sh framework/scripts/install-hooks.sh framework/scripts/validate-docs.sh >/dev/null 2>&1; then
  fail "installation code contains an external install/download command"
else
  pass "no external install/download command in profile code"
fi

printf '\nPassed: %d\nFailed: %d\n' "$pass_count" "$fail_count"
((fail_count == 0))
