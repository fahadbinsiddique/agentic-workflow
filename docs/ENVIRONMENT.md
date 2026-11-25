# Environment and Portability

## Verified environment

- Linux x86_64, GNU Bash 5.3.9, GNU coreutils.
- Full suite executed with an empty environment, `PATH=/usr/bin:/bin`, `LC_ALL=C`, `LANG=C`, and `TMPDIR` defaulting to `/tmp`: 22 suites / 719 assertions / 0 failures.
- Framework integrity check (`bash bin/agentic-init --check`) passed under the same minimal environment.
- Smoke coverage included: non-Git and Git targets, an existing pre-commit hook, hook installation/chaining and restoration, paths with spaces, a dash-prefixed relative target after `--`, symlinked target directories, missing targets, and all four optional-tool declarations with PATH shims that recorded no execution.

## Tooling

- Mandatory: Bash, `find`, `sed`, `awk`, `sort`, `cut`, `tr`, `head`, `date`, `mktemp`.
- Hash tool: `sha256sum` preferred, `shasum -a 256` fallback.
- Optional: Git for hook support. Without Git, installs succeed with zero hooks and a warning per skipped hook.
- Not required: Node.js, Python, npm, npx, uv, or any optional external skill listed by `--list-integrations`.

## Not verified here

macOS, WSL, Windows, and non-GNU userlands were **not executed** in this repository. The code uses portable conventions where fallbacks exist, but this is not a claim of platform support. Before claiming support, run the full suite on the target platform and record the exact OS, shell, utility versions, command, and result.

Known limitations are tracked as FKI-013 in `framework/docs/KNOWN_ISSUES.md`. Static analysis tools (`shellcheck`, `bats`) are not configured; the zero-dependency runner is authoritative and their absence is not presented as a pass.
