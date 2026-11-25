#!/usr/bin/env bash
# Install Git hooks for an installed framework using the same chaining contract
# as agentic-init: an existing, different hook is preserved and run first.
# Hook bodies are embedded so every profile can run this script without an
# additional hooks directory. Hooks are copied, never symlinked.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

HOOK_MARKER='# agentic-init:managed-hook-chain'

usage() {
  cat <<'EOF'
Usage: scripts/install-hooks.sh

Installs pre-commit and pre-push hooks into the active Git hooks directory.
Honors core.hooksPath. An existing different hook is preserved as
<hook>.agentic-init-user and a managed wrapper runs it before the framework
hook. Symlinks are skipped. Re-running is idempotent.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

if ! git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  printf 'Not a Git repository. Run `git init` first, then re-run this script.\n' >&2
  exit 1
fi

configured_hooks_path="$(git -C "$ROOT" config --get core.hooksPath || true)"
if [[ -n "$configured_hooks_path" ]]; then
  if [[ "$configured_hooks_path" = /* ]]; then
    HOOK_PATH="$configured_hooks_path"
  else
    HOOK_PATH="$ROOT/$configured_hooks_path"
  fi
  printf 'core.hooksPath is set; installing into %s\n' "$HOOK_PATH"
else
  HOOK_PATH="$(git -C "$ROOT" rev-parse --git-path hooks)"
  if [[ "$HOOK_PATH" != /* ]]; then
    HOOK_PATH="$ROOT/$HOOK_PATH"
  fi
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-hooks.XXXXXX")" || exit 1
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

write_hook_source() {
  local hook="$1" dest="$2"
  case "$hook" in
    pre-commit)
      cat > "$dest" <<'EOF'
#!/usr/bin/env bash
# Fast checks before commit. Installed by scripts/install-hooks.sh.
#
# Bootstrap: no application checks are configured yet, so this hook runs the
# gate in explicit --docs-only mode. The project owner replaces this with --fast once
# the stack and its checks exist. Do not treat this hook as application
# verification.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$ROOT" ]]; then
  printf 'pre-commit: not inside a Git repository.\n' >&2
  exit 1
fi

printf 'pre-commit: running documentation validation (bootstrap mode)...\n'
exec "$ROOT/scripts/quality-gate.sh" --docs-only
EOF
      ;;
    pre-push)
      cat > "$dest" <<'EOF'
#!/usr/bin/env bash
# Full checks before push. Installed by scripts/install-hooks.sh.
#
# Bootstrap: no application checks are configured yet, so this hook runs the
# gate in explicit --docs-only mode. The project owner replaces this with --full once
# the stack and its checks exist. A bypass with --no-verify must be reported in
# the task/handoff.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$ROOT" ]]; then
  printf 'pre-push: not inside a Git repository.\n' >&2
  exit 1
fi

printf 'pre-push: running documentation validation (bootstrap mode)...\n'
exec "$ROOT/scripts/quality-gate.sh" --docs-only
EOF
      ;;
    *)
      return 1
      ;;
  esac
}

write_wrapper() {
  local user_hook="$1" framework_hook="$2"
  cat <<EOF
#!/usr/bin/env bash
$HOOK_MARKER
# The original project hook runs first. The framework hook always runs after
# it; the wrapper exits non-zero if either hook fails.
set -uo pipefail
rc=0
if [[ -f "$user_hook" && -x "$user_hook" ]]; then
  "$user_hook" "\$@" || rc=\$?
fi
if [[ -f "$framework_hook" && -x "$framework_hook" ]]; then
  "$framework_hook" "\$@" || hook_rc=\$?
  [[ "\${hook_rc:-0}" == "0" ]] || rc="\${hook_rc}"
fi
exit "\$rc"
EOF
}

unique_backup() {
  local base="$1" backup counter=1
  backup="$base.$(date +%Y%m%d%H%M%S)"
  while [[ -e "$backup" ]]; do
    backup="$base.$(date +%Y%m%d%H%M%S).$counter"
    counter=$((counter + 1))
  done
  printf '%s\n' "$backup"
}

install_one_hook() {
  local hook="$1"
  local desired="$TMP_DIR/$hook" dest="$HOOK_PATH/$hook"
  local user_copy="$dest.agentic-init-user"
  local fw_copy="$dest.agentic-init-framework"
  local tmp="$dest.agentic-init-new" backup

  write_hook_source "$hook" "$desired" || return 1

  if [[ -L "$dest" ]]; then
    printf 'Skipping %s: hook destination is a symlink.\n' "$hook" >&2
    return 0
  fi
  if [[ -d "$dest" ]]; then
    printf 'Skipping %s: hook destination is a directory.\n' "$hook" >&2
    return 1
  fi
  if [[ -L "$user_copy" || -L "$fw_copy" ]]; then
    printf 'Skipping %s: managed hook copies must not be symlinks.\n' "$hook" >&2
    return 1
  fi

  if [[ -f "$dest" ]] && grep -qF "$HOOK_MARKER" "$dest" 2>/dev/null; then
    if [[ -f "$fw_copy" ]] && cmp -s "$desired" "$fw_copy"; then
      printf 'Unchanged chained %s at %s\n' "$hook" "$dest"
      return 0
    fi
    cp "$desired" "$fw_copy" || return 1
    chmod +x "$fw_copy" || return 1
    printf 'Updated framework copy for chained %s at %s\n' "$hook" "$dest"
    return 0
  fi

  if [[ ! -e "$dest" ]]; then
    cp "$desired" "$dest" || return 1
    chmod +x "$dest" || return 1
    printf 'Installed %s at %s\n' "$hook" "$dest"
    return 0
  fi

  if ! cmp -s "$desired" "$dest"; then
    # Preserve a different existing hook, including any prior user copy, before
    # writing the managed wrapper. Nothing is replaced silently.
    if [[ -f "$user_copy" ]] && ! cmp -s "$dest" "$user_copy"; then
      backup="$(unique_backup "$user_copy.backup")"
      cp -p "$user_copy" "$backup" || return 1
      printf 'Backed up prior user hook copy to %s\n' "$backup"
    fi
    cp -p "$dest" "$user_copy" || return 1
    cp "$desired" "$fw_copy" || return 1
    chmod +x "$fw_copy" || return 1
    write_wrapper "$user_copy" "$fw_copy" > "$tmp" || return 1
    chmod +x "$tmp" || return 1
    mv "$tmp" "$dest" || return 1
    printf 'Preserved existing %s as %s and installed a managed chain\n' \
      "$hook" "$user_copy"
    return 0
  fi

  printf 'Current framework %s already installed at %s\n' "$hook" "$dest"
  return 0
}

mkdir -p "$HOOK_PATH" || exit 1
for hook in pre-commit pre-push; do
  install_one_hook "$hook" || {
    printf 'Failed to install %s.\n' "$hook" >&2
    exit 1
  }
done

printf '\nHooks are managed copies. Re-run this script after upgrading the framework.\n'
printf 'Existing user hooks run first and are never overwritten.\n'
