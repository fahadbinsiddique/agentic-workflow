#!/usr/bin/env bash
# shellcheck shell=bash
# Install orchestration: build a deterministic plan, validate conflicts, apply
# with backups, and roll back on any failure. No network or external installer
# is ever invoked.

AI_PLAN=()
AI_HOOK_PLAN=()
AI_HOOK_CREATED=()
AI_HOOK_BACKUPS=()
AI_BACKUPS=()
AI_CREATED=()
AI_CREATED_DIRS=()
AI_TEMP=""
AI_MANIFEST_EXISTED=0
AI_CLEAR_INTEGRATIONS=0
AI_BACKUP_DIR_EXISTED=0

ai_plan_init() {
  AI_PLAN=()
  AI_HOOK_PLAN=()
  AI_HOOK_CREATED=()
  AI_HOOK_BACKUPS=()
  AI_BACKUPS=()
  AI_CREATED=()
  AI_CREATED_DIRS=()
  AI_MANIFEST_EXISTED=0
  AI_CLEAR_INTEGRATIONS=0
  AI_BACKUP_DIR_EXISTED=0
  AI_TEMP="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-plan.XXXXXX")" || return 1
}

ai_plan_cleanup() {
  [[ -n "$AI_TEMP" && -d "$AI_TEMP" ]] && rm -rf "$AI_TEMP"
  AI_TEMP=""
}

ai_plan_add() {
  AI_PLAN+=("$1|$2|$3|$4|$5")
}

ai_describe_plan() {
  local target="$1" profile="$2" version="$3" state="$4"
  printf 'framework: agentic-init %s\n' "$version"
  printf 'target:    %s\n' "$target"
  printf 'profile:   %s\n' "$profile"
  printf 'state:     %s\n' "$state"
}

# Internal plan record: ACTION|kind|dst|src|reason
ai_plan_records() {
  local record
  for record in "${AI_PLAN[@]}"; do
    printf '%s\n' "$record"
  done
}

ai_plan_conflicts() {
  local record action
  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action _ <<< "$record"
    [[ "$action" == "CONFLICT" ]] && printf '%s\n' "$record"
  done
}

ai_count_action() {
  local want="$1" record action count=0
  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action _ <<< "$record"
    [[ "$action" == "$want" ]] && count=$((count + 1))
  done
  printf '%d\n' "$count"
}

# Hard conflicts describe unsafe or malformed state that --force must never
# bypass. Soft conflicts are ordinary user edits that --force can back up.
ai_count_conflicts() {
  printf '%d\n' "$(( $(ai_count_action CONFLICT) + $(ai_count_action CONFLICT_HARD) ))"
}

# Build the complete plan without writing to the target.
ai_plan_install() {
  local root="$1" target="$2" profile="$3" version="$4" date="$5"
  local force="$6" integrations_csv="$7" skills_csv="${8:-}"
  local manifest desired_hash current_hash current_or_merged
  local line src dst kind render desired merged reason n=0

  manifest="$(ai_load_source_manifest "$root")" || return 1
  ai_validate_source_entries "$root" "$manifest" || return 1
  ai_render_init_context "$target" "$version" "$date"

  # If skills_csv is provided, build a lookup set for fast filtering
  local skills_lookup=""
  if [[ -n "$skills_csv" ]]; then
    skills_lookup=",$skills_csv,"
  fi

  while IFS= read -r line; do
    IFS='|' read -r src dst kind render <<< "$line"

    # Filter skills if skills_csv is provided
    if [[ -n "$skills_csv" && "$dst" == .agents/skills/*/SKILL.md ]]; then
      local skill_id="${dst#.agents/skills/}"
      skill_id="${skill_id%%/*}"
      [[ "$skills_lookup" == *",$skill_id,"* ]] || continue
    fi

    n=$((n + 1))
    desired="$AI_TEMP/desired.$n"
    merged="$AI_TEMP/merged.$n"
    ai_materialize "$root/$src" "$render" "$desired" "$root" || return 1

    if [[ "$kind" == "managed" ]]; then
      ai_block_merge "$desired" "$target/$dst" "$merged" || return 1
      current_or_merged="$merged"
    else
      current_or_merged="$desired"
    fi

    desired_hash="$(ai_hash_file "$current_or_merged")" || return 1
    if [[ -L "$target/$dst" ]]; then
      ai_plan_add CONFLICT "$kind" "$dst" "$src" "destination is a symlink"
      continue
    fi
    if [[ -d "$target/$dst" ]]; then
      ai_plan_add CONFLICT "$kind" "$dst" "$src" "destination is a directory"
      continue
    fi
    if [[ ! -e "$target/$dst" ]]; then
      ai_plan_add CREATE "$kind" "$dst" "$src" "new file"
      continue
    fi
    current_hash="$(ai_hash_file "$target/$dst")" || {
      ai_plan_add CONFLICT "$kind" "$dst" "$src" "destination is unreadable"
      continue
    }
    if [[ "$current_hash" == "$desired_hash" ]]; then
      ai_plan_add NOOP "$kind" "$dst" "$src" "already current"
      continue
    fi
    if [[ "$kind" == "managed" ]]; then
      ai_plan_add REPLACE "$kind" "$dst" "$src" "managed block updated"
      continue
    fi
    if [[ "$force" == "1" ]]; then
      ai_plan_add REPLACE "$kind" "$dst" "$src" "user file replaced with backup (--force)"
      continue
    fi
    reason="existing file differs; use --force to back up and replace"
    ai_plan_add CONFLICT "$kind" "$dst" "$src" "$reason"
  done < <(ai_manifest_entries "$manifest" "$profile")

  # Integrations are declaration-only; record them in the plan for reporting.
  if [[ -n "$integrations_csv" ]]; then
    local old_ifs="$IFS" id
    IFS=','
    for id in $integrations_csv; do
      IFS="$old_ifs"
      ai_integration_valid "$root" "$id" || return 1
      AI_PLAN+=("INTEGRATION|declaration|$id|-|opt-in, no execution")
      IFS=','
    done
    IFS="$old_ifs"
  fi
  return 0
}

# Check every component of a recorded relative path, not only the final file.
# A symlinked parent would let a backup or strip operation escape the target;
# planning must reject it before a real run could fail during apply.
ai_recorded_path_has_symlink() {
  local target="$1" relative="$2"
  local cursor="$target" rest="$relative" part
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    cursor="$cursor/$part"
    [[ -L "$cursor" ]] && return 0
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
  done
  return 1
}

# Reconcile files recorded by an earlier installation that are absent from the
# currently selected profile. Everything is planned and staged before any write.
ai_plan_update_orphans() {
  local target="$1" force="$2"
  local manifest record rec current_hash hash mode strip n=0 desired
  local dst kind action2 kind2 dst2 src2 reason2

  manifest="$(ai_installed_manifest_path "$target")"
  [[ -f "$manifest" ]] || return 0
  ai_validate_installed_manifest "$manifest" || return "$AI_EXIT_VALIDATION"

  while IFS= read -r record; do
    IFS='|' read -r dst hash kind mode <<< "$record"
    desired=0
    for rec in "${AI_PLAN[@]}"; do
      IFS='|' read -r action2 kind2 dst2 src2 reason2 <<< "$rec"
      [[ "$action2" == "INTEGRATION" ]] && continue
      [[ "$dst2" == "$dst" ]] && { desired=1; break; }
    done
    (( desired == 1 )) && continue

    if [[ "$kind" != "managed" && "$kind" != "owned" ]]; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "unknown recorded file kind"
      continue
    fi
    if ! ai_safe_relative "$dst"; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "unsafe recorded path"
      continue
    fi
    if ai_recorded_path_has_symlink "$target" "$dst"; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "symlink in recorded path"
      continue
    fi
    if [[ -e "$target/$dst" && ! -f "$target/$dst" ]]; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "recorded path is not a regular file"
      continue
    fi
    if [[ ! -f "$target/$dst" ]]; then
      ai_plan_add SKIP "$kind" "$dst" "-" "recorded file is already absent"
      continue
    fi
    current_hash="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
    # Managed orphans are stripped, so user content outside the markers is
    # preserved by the strip itself; only owned orphans need a hash gate.
    if [[ "$kind" == "owned" && "$force" != "1" && "$current_hash" != "$hash" ]]; then
      ai_plan_add CONFLICT "$kind" "$dst" "-" "orphan modified after installation; use --force"
      continue
    fi

    n=$((n + 1))
    if [[ "$kind" == "managed" ]]; then
      strip="$AI_TEMP/orphan-strip.$n"
      ai_block_strip "$target/$dst" "$strip" || return "$AI_EXIT_VALIDATION"
      if [[ -s "$strip" ]]; then
        ai_plan_add ORPHAN_STRIP "$kind" "$dst" "$strip" "managed block removed after profile change"
      else
        ai_plan_add ORPHAN_REMOVE "$kind" "$dst" "-" "managed file emptied after profile change"
      fi
    else
      ai_plan_add ORPHAN_REMOVE "$kind" "$dst" "-" "file no longer in selected profile"
    fi
  done < <(ai_manifest_files "$target")
  return 0
}

# Build a read-only removal plan. Both --remove --dry-run and --remove use it,
# so the reported conflicts are exactly the conflicts that stop a real removal.
ai_plan_remove() {
  local target="$1" force="$2"
  local manifest record dst hash kind mode name owner hook_hash hook_dir dest user_copy
  local current_hash strip n=0

  manifest="$(ai_installed_manifest_path "$target")"
  [[ -f "$manifest" ]] || {
    ai_error "no installation manifest at $target"
    return "$AI_EXIT_PREFLIGHT"
  }
  ai_validate_installed_manifest "$manifest" || return "$AI_EXIT_VALIDATION"
  [[ -L "$target/.agentic" ]] && {
    ai_error "state directory is a symlink: $target/.agentic"
    return "$AI_EXIT_PREFLIGHT"
  }

  while IFS= read -r record; do
    IFS='|' read -r dst hash kind mode <<< "$record"
    if [[ "$kind" != "managed" && "$kind" != "owned" ]]; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "unknown recorded file kind"
      continue
    fi
    if ! ai_safe_relative "$dst"; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "unsafe recorded path"
      continue
    fi
    if ai_recorded_path_has_symlink "$target" "$dst"; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "symlink in recorded path"
      continue
    fi
    if [[ -e "$target/$dst" && ! -f "$target/$dst" ]]; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "-" "recorded path is not a regular file"
      continue
    fi
    if [[ ! -f "$target/$dst" ]]; then
      ai_plan_add SKIP "$kind" "$dst" "-" "recorded file is already absent"
      continue
    fi
    current_hash="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
    if [[ "$force" != "1" && "$current_hash" != "$hash" ]]; then
      ai_plan_add CONFLICT "$kind" "$dst" "-" "file modified after installation; use --force"
      continue
    fi
    n=$((n + 1))
    if [[ "$kind" == "managed" ]]; then
      strip="$AI_TEMP/remove-strip.$n"
      ai_block_strip "$target/$dst" "$strip" || return "$AI_EXIT_VALIDATION"
      ai_plan_add STRIP_FILE "$kind" "$dst" "$strip" "managed block stripped"
    else
      ai_plan_add REMOVE_FILE "$kind" "$dst" "-" "owned file removed"
    fi
  done < <(ai_manifest_files "$target")

  while IFS= read -r record; do
    IFS='|' read -r name owner hook_hash <<< "$record"
    if [[ -z "$name" || "$name" == */* || "$name" == "." || "$name" == ".." ]]; then
      ai_plan_add CONFLICT_HARD hook "$name" "-" "unsafe recorded hook name"
      continue
    fi
    hook_dir="$(ai_hook_dir "$target")" || {
      ai_plan_add SKIP hook "$name" "-" "no Git hook directory"
      continue
    }
    dest="$hook_dir/$name"
    user_copy="$dest.agentic-init-user"
    # A user-supplied symlink is never followed or replaced. ai_hook_remove
    # leaves it untouched, so the plan records a skip rather than a conflict.
    if [[ -L "$dest" ]]; then
      ai_plan_add SKIP hook "$name" "-" "symlinked hook preserved"
      continue
    fi
    if [[ -f "$user_copy" ]]; then
      ai_plan_add HOOK_RESTORE hook "$name" "-" "original user hook restored"
      continue
    fi
    if [[ -f "$dest" ]] && grep -qF "$AI_HOOK_MARKER" "$dest" 2>/dev/null; then
      ai_plan_add HOOK_REMOVE hook "$name" "-" "managed hook chain removed"
      continue
    fi
    if [[ -f "$dest" ]]; then
      current_hash="$(ai_hash_file "$dest" 2>/dev/null || true)"
      if [[ "$current_hash" == "$hook_hash" ]]; then
        ai_plan_add HOOK_REMOVE hook "$name" "$hook_hash" "framework hook removed"
      elif [[ "$force" == "1" ]]; then
        ai_plan_add KEEP_HOOK hook "$name" "-" "modified hook preserved despite --force"
      else
        ai_plan_add CONFLICT hook "$name" "-" "hook modified after installation; use --force"
      fi
      continue
    fi
    ai_plan_add SKIP hook "$name" "-" "hook is already absent"
  done < <(ai_manifest_hooks "$target")
  return 0
}

ai_plan_report() {
  local record action kind dst src reason create=0 replace=0 noop=0 conflict=0
  local orphan_remove=0 orphan_strip=0 remove_file=0 strip_file=0
  local hook_restore=0 hook_remove=0 keep_hook=0 skip=0 integration=0
  printf 'Plan:\n'
  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action kind dst src reason <<< "$record"
    case "$action" in
      CREATE)         create=$((create + 1)) ;;
      REPLACE)        replace=$((replace + 1)) ;;
      NOOP)           noop=$((noop + 1)) ;;
      CONFLICT|CONFLICT_HARD) conflict=$((conflict + 1)) ;;
      ORPHAN_REMOVE)  orphan_remove=$((orphan_remove + 1)) ;;
      ORPHAN_STRIP)   orphan_strip=$((orphan_strip + 1)) ;;
      REMOVE_FILE)    remove_file=$((remove_file + 1)) ;;
      STRIP_FILE)     strip_file=$((strip_file + 1)) ;;
      HOOK_RESTORE)   hook_restore=$((hook_restore + 1)) ;;
      HOOK_REMOVE)    hook_remove=$((hook_remove + 1)) ;;
      KEEP_HOOK)      keep_hook=$((keep_hook + 1)) ;;
      SKIP)           skip=$((skip + 1)) ;;
      INTEGRATION)    integration=$((integration + 1)) ;;
    esac
    printf '  %-13s %-8s %s\n' "$action" "$kind" "$dst"
    [[ -n "$reason" ]] && printf '                reason: %s\n' "$reason"
  done
  printf 'Summary: create=%d replace=%d unchanged=%d orphan-remove=%d orphan-strip=%d conflict=%d\n' \
    "$create" "$replace" "$noop" "$orphan_remove" "$orphan_strip" "$conflict"
  if (( remove_file + strip_file + hook_restore + hook_remove + keep_hook + skip + integration > 0 )); then
    printf 'Removal: file=%d strip=%d hook-restore=%d hook-remove=%d keep=%d skip=%d declaration=%d\n' \
      "$remove_file" "$strip_file" "$hook_restore" "$hook_remove" "$keep_hook" "$skip" "$integration"
  fi
}

ai_ensure_parent() {
  local target="$1" dst="$2" parent="" dir="$target" rel="" part
  local -a parts=()
  parent="$(dirname "$dst")"
  [[ "$parent" == "." ]] && return 0
  IFS='/' read -r -a parts <<< "$parent"
  for part in "${parts[@]}"; do
    [[ -z "$part" ]] && continue
    ai_safe_relative "$part" || return 1
    rel="${rel:+$rel/}$part"
    dir="$target/$rel"
    [[ -L "$dir" ]] && {
      ai_error "symlink in destination path: $rel"
      return 1
    }
    if [[ ! -d "$dir" ]]; then
      mkdir "$dir" || return 1
      AI_CREATED_DIRS+=("$dir")
    fi
  done
  return 0
}

ai_write_dest() {
  local source="$1" dest="$2" executable="$3"
  [[ -L "$dest" ]] && {
    ai_error "refusing to write through symlink: $dest"
    return 1
  }
  cp "$source" "$dest" || return 1
  if [[ "$executable" == "1" ]]; then
    chmod +x "$dest" || return 1
  fi
  return 0
}

ai_rollback() {
  local target="$1" backup_dir="$2" backup rel i name
  ai_error "installation failed; rolling back"

  for backup in "${AI_BACKUPS[@]}"; do
    rel="${backup#$backup_dir/}"
    if [[ -f "$backup" ]]; then
      if cp -p "$backup" "$target/$rel"; then
        rm -f "$backup" || ai_warn "could not remove backup copy for $rel"
      else
        ai_warn "could not restore $rel"
      fi
    fi
  done
  for rel in "${AI_CREATED[@]}"; do
    rm -f "$target/$rel" || ai_warn "could not remove created file $rel"
  done
  rm -f "$target/.agentic/.manifest.json.tmp.$$"
  for ((i = ${#AI_CREATED_DIRS[@]} - 1; i >= 0; i--)); do
    rmdir "${AI_CREATED_DIRS[$i]}" 2>/dev/null || true
  done

  for name in "${AI_HOOK_CREATED[@]}"; do
    local hook_dir
    hook_dir="$(ai_hook_dir "$target")" || continue
    rm -f "$hook_dir/$name" "$hook_dir/$name.agentic-init-framework" \
      "$hook_dir/$name.agentic-init-user" || ai_warn "could not remove hook $name"
  done
  local rec owner
  for rec in "${AI_HOOK_PLAN[@]}"; do
    IFS='|' read -r name owner _ <<< "$rec"
    [[ "$owner" == "chained" ]] || continue
    ai_hook_remove "$target" "$name" "" 1 || ai_warn "could not restore hook $name"
    rm -f "$backup_dir/hooks/$name"
  done

  # A failed apply must not leave recovery artifacts behind. Only remove a
  # backup directory that this apply created; pre-existing histories are kept.
  if [[ "$AI_BACKUP_DIR_EXISTED" == "0" && -d "$backup_dir" ]]; then
    rm -rf "$backup_dir" || ai_warn "could not remove backup directory"
  fi

  if [[ "$AI_MANIFEST_EXISTED" == "0" ]]; then
    rm -f "$target/.agentic/manifest.json"
  fi
  ai_warn "rollback complete; no partial installation remains"
  return 1
}

# Apply a previously built plan. All writes are recorded for rollback.
ai_apply_plan() {
  local root="$1" target="$2" profile="$3" version="$4" date="$5"
  local installed_at="$6" integrations_csv="$7" force="$8"
  local clear_integrations="${9:-$AI_CLEAR_INTEGRATIONS}"
  local skills_csv="${10:-}"
  local backup_name backup_dir state_dir record action kind dst src reason
  local n=0 desired merged final_source executable hook_record name owner hash
  local doc tmpdoc backed

  HOOKS_ENABLED="${HOOKS_ENABLED:-1}"
  state_dir="$target/.agentic"
  [[ -L "$state_dir" ]] && {
    ai_error "state directory is a symlink: $state_dir"
    return 1
  }
  if (( $(ai_count_conflicts) > 0 )); then
    ai_error "cannot apply a plan with unresolved conflicts"
    ai_plan_report >&2
    return "$AI_EXIT_CONFLICT"
  fi
  [[ -f "$state_dir/manifest.json" ]] && AI_MANIFEST_EXISTED=1
  backup_name="$(ai_backup_name)"
  backup_dir="$(ai_backup_root "$target")/$backup_name"
  AI_BACKUP_DIR_EXISTED=0
  [[ -d "$backup_dir" ]] && AI_BACKUP_DIR_EXISTED=1

  ai_manifest_reset

  # With --no-hooks, keep existing hook records so a later removal can still
  # clean up hook files that remain on disk. The hook files are not refreshed.
  if [[ "$HOOKS_ENABLED" != "1" && -f "$state_dir/manifest.json" ]]; then
    while IFS= read -r record; do
      IFS='|' read -r name owner hash <<< "$record"
      AI_HOOK_PLAN+=("$name|$owner|$hash")
      ai_manifest_add_hook "$name" "$owner" "$hash"
    done < <(ai_manifest_hooks "$target")
  fi

  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action kind dst src reason <<< "$record"
    if [[ "$action" == "INTEGRATION" ]]; then
      ai_manifest_add_integration "$dst"
      continue
    fi

    # Orphans belong to the previous profile only. Back them up before any
    # change and do not record them in the new manifest.
    case "$action" in
      ORPHAN_REMOVE)
        backed="$(ai_create_backup "$target" "$dst" "$backup_dir")" || {
          ai_rollback "$target" "$backup_dir"; return $?;
        }
        AI_BACKUPS+=("$backed")
        rm -f "$target/$dst" || { ai_rollback "$target" "$backup_dir"; return $?; }
        continue
        ;;
      ORPHAN_STRIP)
        backed="$(ai_create_backup "$target" "$dst" "$backup_dir")" || {
          ai_rollback "$target" "$backup_dir"; return $?;
        }
        AI_BACKUPS+=("$backed")
        if [[ -s "$src" ]]; then
          cp "$src" "$target/$dst" || { ai_rollback "$target" "$backup_dir"; return $?; }
        else
          rm -f "$target/$dst" || { ai_rollback "$target" "$backup_dir"; return $?; }
        fi
        continue
        ;;
      SKIP)
        continue
        ;;
    esac

    # ai_plan_install stages one desired/merged pair per manifest entry,
    # including NOOP entries. Advance this index for every file record so a
    # partial plan always selects its own staged copy.
    n=$((n + 1))
    desired="$AI_TEMP/desired.$n"
    merged="$AI_TEMP/merged.$n"

    case "$action" in
      NOOP)
        final_source="$target/$dst"
        ;;
      CREATE|REPLACE)
        if [[ "$kind" == "managed" ]]; then
          final_source="$merged"
        else
          final_source="$desired"
        fi
        ai_ensure_parent "$target" "$dst" || { ai_rollback "$target" "$backup_dir"; return $?; }
        if [[ "$action" == "REPLACE" ]]; then
          backed="$(ai_create_backup "$target" "$dst" "$backup_dir")" || {
            ai_rollback "$target" "$backup_dir"; return $?;
          }
          AI_BACKUPS+=("$backed")
        else
          AI_CREATED+=("$dst")
        fi
        executable=0
        [[ -x "$final_source" ]] && executable=1
        ai_write_dest "$final_source" "$target/$dst" "$executable" || {
          ai_rollback "$target" "$backup_dir"; return $?;
        }
        ;;
      CONFLICT)
        ai_error "unresolved conflict: $dst ($reason)"
        return "$AI_EXIT_CONFLICT"
        ;;
      *)
        ai_error "unknown plan action: $action"
        ai_rollback "$target" "$backup_dir"; return $?
        ;;
    esac

    local mode
    hash="$(ai_hash_file "$target/$dst")" || { ai_rollback "$target" "$backup_dir"; return $?; }
    mode=644
    [[ -x "$target/$dst" ]] && mode=755
    ai_manifest_add_file "$dst" "$hash" "$kind" "$mode"
  done

  if [[ "$HOOKS_ENABLED" == "1" ]]; then
    local hook src_hook
    while IFS= read -r hook; do
      src_hook="framework/hooks/$hook"
      hook_record="$(ai_hook_install "$target" "$hook" "$root/$src_hook" "$backup_dir")" || {
        ai_rollback "$target" "$backup_dir"; return $?;
      }
      [[ -n "$hook_record" ]] || continue
      IFS='|' read -r name owner hash <<< "$hook_record"
      if [[ "$owner" == "framework-new" ]]; then
        AI_HOOK_CREATED+=("$name")
        owner="framework"
      fi
      AI_HOOK_PLAN+=("$name|$owner|$hash")
      ai_manifest_add_hook "$name" "$owner" "$hash"
    done < <(ai_hook_names)
  fi

  doc="$state_dir/INTEGRATIONS.md"
  if [[ "$clear_integrations" == "1" && -f "$doc" ]]; then
    backed="$(ai_create_backup "$target" ".agentic/INTEGRATIONS.md" "$backup_dir")" || {
      ai_rollback "$target" "$backup_dir"; return $?;
    }
    AI_BACKUPS+=("$backed")
    rm -f "$doc" || { ai_rollback "$target" "$backup_dir"; return $?; }
  fi

  if [[ -n "$integrations_csv" ]]; then
    tmpdoc="$AI_TEMP/integrations-doc"
    ai_write_integrations_doc "$target" "$root" "$integrations_csv" "$tmpdoc" >/dev/null || {
      ai_rollback "$target" "$backup_dir"; return $?;
    }
    if [[ -f "$doc" ]]; then
      if ! cmp -s "$tmpdoc" "$doc"; then
        backed="$(ai_create_backup "$target" ".agentic/INTEGRATIONS.md" "$backup_dir")" || {
          ai_rollback "$target" "$backup_dir"; return $?;
        }
        AI_BACKUPS+=("$backed")
        cp "$tmpdoc" "$doc" || { ai_rollback "$target" "$backup_dir"; return $?; }
      fi
    else
      if [[ ! -d "$state_dir" ]]; then
        mkdir -p "$state_dir" || { ai_rollback "$target" "$backup_dir"; return $?; }
        AI_CREATED_DIRS+=("$state_dir")
      fi
      cp "$tmpdoc" "$doc" || { ai_rollback "$target" "$backup_dir"; return $?; }
      AI_CREATED+=(".agentic/INTEGRATIONS.md")
    fi
  fi

  if [[ ! -d "$state_dir" ]]; then
    mkdir -p "$state_dir" || { ai_rollback "$target" "$backup_dir"; return $?; }
    AI_CREATED_DIRS+=("$state_dir")
  fi

  # Add skills to manifest from installed skill entries
  if [[ -n "$skills_csv" ]]; then
    local old_ifs="$IFS" id
    IFS=','
    for id in $skills_csv; do
      IFS="$old_ifs"
      ai_skill_valid "$id" && ai_manifest_add_skill "$id" "true"
      IFS=','
    done
    IFS="$old_ifs"
  else
    # Default: all skills in plan (backward compatible)
    local skill_dst
    for record in "${AI_PLAN[@]}"; do
      IFS='|' read -r action kind dst src reason <<< "$record"
      if [[ "$action" != "INTEGRATION" && "$dst" == .agents/skills/*/SKILL.md ]]; then
        skill_dst="${dst#.agents/skills/}"
        skill_dst="${skill_dst%%/*}"
        ai_manifest_add_skill "$skill_dst" "true"
      fi
    done
  fi

  # Write skills advisory document
  if [[ -n "$skills_csv" ]]; then
    ai_write_skills_doc "$target" "$root" "$skills_csv" >/dev/null || {
      ai_rollback "$target" "$backup_dir"; return $?;
    }
  fi

  ai_manifest_write "$target" "$version" "$profile" "$date" "$installed_at" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }

  printf 'install: %s\n' "$target"
  printf 'profile: %s\n' "$profile"
  printf 'backup:  %s\n' "$backup_dir"
  printf 'files:   created=%d replaced=%d unchanged=%d orphan-removed=%d orphan-stripped=%d\n' \
    "$(ai_count_action CREATE)" "$(ai_count_action REPLACE)" "$(ai_count_action NOOP)" \
    "$(ai_count_action ORPHAN_REMOVE)" "$(ai_count_action ORPHAN_STRIP)"
  printf 'hooks:   %s\n' "${#AI_HOOK_PLAN[@]}"
  printf 'integrations: %s (declaration only)\n' "${#AI_MANIFEST_INTEGRATIONS[@]}"
  return 0
}

ai_install() {
  local root="$1" target="$2" profile="$3" version="$4" date="$5"
  local installed_at integrations_csv force existing_at clear_integrations installed_manifest skills_csv

  HOOKS_ENABLED="${HOOKS_ENABLED:-1}"
  installed_at="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || printf 'unknown-time')"
  integrations_csv="$6"
  force="$7"
  clear_integrations="${8:-0}"
  skills_csv="${9:-}"
  installed_manifest="$(ai_installed_manifest_path "$target")"

  if [[ -f "$installed_manifest" ]]; then
    ai_validate_installed_manifest "$installed_manifest" || return "$AI_EXIT_VALIDATION"
    existing_at="$(ai_manifest_field "$target" installed_at 2>/dev/null || true)"
    [[ -n "$existing_at" ]] && installed_at="$existing_at"
  fi

  ai_plan_init || return "$AI_EXIT_ERROR"
  if ! ai_plan_install "$root" "$target" "$profile" "$version" "$date" "$force" "$integrations_csv" "$skills_csv"; then
    ai_plan_cleanup
    return "$AI_EXIT_VALIDATION"
  fi
  if [[ -f "$installed_manifest" ]]; then
    ai_plan_update_orphans "$target" "$force" || {
      ai_plan_cleanup
      return "$AI_EXIT_VALIDATION"
    }
  fi
  if [[ "$(ai_count_action CONFLICT_HARD)" -gt 0 ]] || \
     { [[ "$(ai_count_action CONFLICT)" -gt 0 ]] && [[ "$force" != "1" ]]; }; then
    ai_error "installation aborted: unresolved conflicts"
    ai_plan_report >&2
    ai_plan_cleanup
    return "$AI_EXIT_CONFLICT"
  fi

  ai_apply_plan "$root" "$target" "$profile" "$version" "$date" \
    "$installed_at" "$integrations_csv" "$force" "$clear_integrations" "$skills_csv"
  local rc=$?
  ai_plan_cleanup
  return "$rc"
}

ai_rollback_remove() {
  local target="$1" backup_dir="$2" backup rel name
  ai_error "removal failed; restoring backups"
  for backup in "${AI_BACKUPS[@]}"; do
    rel="${backup#$backup_dir/}"
    [[ -f "$backup" ]] && cp -p "$backup" "$target/$rel" || ai_warn "could not restore $rel"
  done
  for name in "${AI_HOOK_BACKUPS[@]}"; do
    local hook_dir
    hook_dir="$(ai_hook_dir "$target")" || continue
    if [[ -f "$backup_dir/hooks/$name" ]]; then
      cp -p "$backup_dir/hooks/$name" "$hook_dir/$name" || ai_warn "could not restore hook $name"
    fi
  done
  return 1
}

ai_uninstall() {
  local target="$1" force="$2"
  local backup_dir backup_name record action kind dst src reason name
  local backed hook_dir dest rc=0 rel conflicts remove_rc

  [[ -f "$target/.agentic/manifest.json" ]] || {
    ai_error "no installation manifest at $target"
    return "$AI_EXIT_PREFLIGHT"
  }
  [[ -n "$AI_TEMP" && -d "$AI_TEMP" ]] || {
    AI_TEMP="$(mktemp -d "${TMPDIR:-/tmp}/agentic-init-remove.XXXXXX")" || return "$AI_EXIT_ERROR"
  }
  AI_BACKUPS=()
  AI_HOOK_BACKUPS=()
  backup_name="$(ai_backup_name)-uninstall"
  backup_dir="$(ai_backup_root "$target")/$backup_name"

  ai_plan_remove "$target" "$force" || {
    remove_rc=$?
    ai_plan_cleanup
    return "$remove_rc"
  }
  conflicts="$(ai_count_conflicts)"
  if (( conflicts > 0 )); then
    ai_error "removal aborted: $conflicts modified or unsafe path(s); no files were removed"
    ai_plan_report >&2
    ai_plan_cleanup
    return "$AI_EXIT_CONFLICT"
  fi

  # Back up every file, hook, and state file that this removal will change.
  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action kind dst src reason <<< "$record"
    case "$action" in
      REMOVE_FILE|STRIP_FILE)
        backed="$(ai_create_backup "$target" "$dst" "$backup_dir")" || {
          ai_rollback_remove "$target" "$backup_dir"; ai_plan_cleanup; return $?;
        }
        AI_BACKUPS+=("$backed")
        ;;
    esac
  done
  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action kind dst src reason <<< "$record"
    case "$action" in
      HOOK_RESTORE|HOOK_REMOVE)
        hook_dir="$(ai_hook_dir "$target")" || continue
        dest="$hook_dir/$dst"
        mkdir -p "$backup_dir/hooks" || {
          ai_rollback_remove "$target" "$backup_dir"; ai_plan_cleanup; return 1;
        }
        local hook_file hook_name
        for hook_name in "$dst" "$dst.agentic-init-user" "$dst.agentic-init-framework"; do
          hook_file="$hook_dir/$hook_name"
          [[ -f "$hook_file" && ! -L "$hook_file" ]] || continue
          cp -p "$hook_file" "$backup_dir/hooks/$hook_name" || {
            ai_rollback_remove "$target" "$backup_dir"; ai_plan_cleanup; return 1;
          }
          AI_HOOK_BACKUPS+=("$hook_name")
        done
        ;;
    esac
  done
  for rel in .agentic/manifest.json .agentic/INTEGRATIONS.md; do
    [[ -f "$target/$rel" && ! -L "$target/$rel" ]] || continue
    backed="$(ai_create_backup "$target" "$rel" "$backup_dir")" || {
      ai_rollback_remove "$target" "$backup_dir"; ai_plan_cleanup; return $?;
    }
    AI_BACKUPS+=("$backed")
  done

  for record in "${AI_PLAN[@]}"; do
    IFS='|' read -r action kind dst src reason <<< "$record"
    case "$action" in
      REMOVE_FILE)
        rm -f "$target/$dst" || rc=1
        ;;
      STRIP_FILE)
        if [[ -s "$src" ]]; then
          cp "$src" "$target/$dst" || rc=1
        else
          rm -f "$target/$dst" || rc=1
        fi
        ;;
      HOOK_RESTORE|HOOK_REMOVE)
        ai_hook_remove "$target" "$dst" "$src" 1 || rc=1
        ;;
      KEEP_HOOK|SKIP|CONFLICT)
        ;;
    esac
  done

  if (( rc != 0 )); then
    ai_rollback_remove "$target" "$backup_dir"
    ai_plan_cleanup
    return "$rc"
  fi

  rm -f "$target/.agentic/manifest.json" "$target/.agentic/INTEGRATIONS.md" || rc=1
  if (( rc != 0 )); then
    ai_rollback_remove "$target" "$backup_dir"
    ai_plan_cleanup
    return "$rc"
  fi
  printf 'remove: %s\n' "$target"
  printf 'backup: %s\n' "$backup_dir"
  printf 'status: complete\n'
  ai_plan_cleanup
  return 0
}
