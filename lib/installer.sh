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
AI_STATE_DIR_EXISTED=0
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
  AI_STATE_DIR_EXISTED=0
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
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
    printf '%s\n' "$record"
  done
}

ai_plan_conflicts() {
  local record action
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
    IFS='|' read -r action _ <<< "$record"
    [[ "$action" == "CONFLICT" ]] && printf '%s\n' "$record"
  done
}

ai_count_action() {
  local want="$1" record action count=0
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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

  # If skills_csv is provided, validate every requested ID against the skill
  # entries that the selected profile actually installs. This prevents a
  # minimal-profile install from recording skills it never copies (AEF-015).
  local skills_lookup="" skill_id available_skills=","
  if [[ -n "$skills_csv" ]]; then
    while IFS='|' read -r src dst kind render; do
      [[ "$dst" == .agents/skills/*/SKILL.md ]] || continue
      skill_id="${dst#.agents/skills/}"
      skill_id="${skill_id%%/*}"
      ai_skill_valid "$skill_id" || continue
      available_skills="${available_skills}${skill_id},"
    done < <(ai_manifest_entries "$manifest" "$profile")
    while IFS= read -r skill_id; do
      [[ -n "$skill_id" ]] || continue
      if [[ "$available_skills" != *",$skill_id,"* ]]; then
        ai_error "profile $profile does not install skill: $skill_id"
        return 1
      fi
      skills_lookup="${skills_lookup:+$skills_lookup,}$skill_id"
    done < <(ai_skill_csv_ids "$skills_csv")
    skills_lookup=",$skills_lookup,"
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

    # A symlinked parent would let apply fail midway or write outside the
    # target. Reject it during planning as a hard conflict so --dry-run and a
    # real install/update report the same verdict before any mutation.
    if ai_parent_path_has_symlink "$target" "$dst"; then
      ai_plan_add CONFLICT_HARD "$kind" "$dst" "$src" "symlink in destination path"
      continue
    fi

    if [[ "$kind" == "managed" ]]; then
      ai_block_merge "$desired" "$target/$dst" "$merged" || return 1
      current_or_merged="$merged"
    else
      current_or_merged="$desired"
    fi

    desired_hash="$(ai_hash_file "$current_or_merged")" || return 1
    if [[ -L "$target/$dst" ]]; then
      if [[ "$dst" == .agents/skills/*/SKILL.md ]]; then
        ai_plan_add CONFLICT_HARD "$kind" "$dst" "$src" "skill destination is a symlink"
      else
        ai_plan_add CONFLICT "$kind" "$dst" "$src" "destination is a symlink"
      fi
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

# Check only the parent components of a destination. The final component has
# its own conflict handling so an existing destination symlink keeps its
# specific reason, while a symlinked directory anywhere above it is rejected.
ai_parent_path_has_symlink() {
  local target="$1" relative="$2" parent
  parent="$(dirname "$relative")"
  [[ "$parent" == "." ]] && return 1
  ai_recorded_path_has_symlink "$target" "$parent"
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
    for rec in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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
  for part in ${parts[@]+"${parts[@]}"}; do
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

# Build the pre-mutation journal from the same plan the apply loop will use.
ai_journal_build_lines() {
  local root="$1" target="$2" backup_name="$3" skills_csv="$4"
  local integrations_csv="$5" clear_integrations="$6" hooks_enabled="$7"
  local out="$AI_TEMP/journal-lines"
  local record action kind dst src reason n=0 desired merged final_source expected backup_rel
  local backup_digest name hook_src hash doc created
  local integrations_expected="" skills_expected=""

  # Stage the exact generated state documents before publishing the journal so
  # recovery can prove whether a state file was changed after an interruption.
  # These helpers accept an explicit output path and do not create target state.
  if [[ -n "$integrations_csv" ]]; then
    integrations_expected="$AI_TEMP/state-integrations-expected"
    ai_write_integrations_doc "$target" "$root" "$integrations_csv" \
      "$integrations_expected" >/dev/null || return 1
  fi
  if [[ -n "$skills_csv" ]]; then
    skills_expected="$AI_TEMP/state-skills-expected"
    ai_write_skills_doc "$target" "$root" "$skills_csv" \
      "$skills_expected" >/dev/null || return 1
  fi

  {
    printf 'backup_dir|.agentic/backups/%s\n' "$backup_name"
    printf 'backup_dir_existed|%d\n' "$AI_BACKUP_DIR_EXISTED"
    printf 'manifest_existed|%d\n' "$AI_MANIFEST_EXISTED"
    printf 'state_dir_existed|%d\n' "$AI_STATE_DIR_EXISTED"
    printf 'hooks_enabled|%s\n' "$hooks_enabled"
    printf 'commit_hash|\n'
    # Provenance for a manifest created by this transaction. Recovery may
    # delete a generated manifest only when this digest is recorded and still
    # matches. Legacy journals leave it blank and are handled conservatively.
    printf 'manifest_hash|\n'

    for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
      IFS='|' read -r action kind dst src reason <<< "$record"
      case "$action" in
        INTEGRATION|SKIP) continue ;;
        ORPHAN_REMOVE|ORPHAN_STRIP)
          backup_rel=".agentic/backups/$backup_name/$dst"
          # ORPHAN_STRIP must record the hash of the stripped file. Without
          # it recovery cannot distinguish a completed strip from user edits.
          # ORPHAN_REMOVE records the pre-removal hash, which is also the hash
          # of the backup used to reverse the removal.
          if [[ "$action" == "ORPHAN_STRIP" ]]; then
            expected="$(ai_hash_file "$src" 2>/dev/null || true)"
          else
            expected="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
          fi
          # Record the digest of the bytes that will be backed up. Recovery
          # validates it before restoring; legacy records omit this field.
          backup_digest="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
          printf 'PLAN|%s|%s|%s|%s|%s\n' "$action" "$dst" "${expected:--}" \
            "$backup_rel" "${backup_digest:--}"
          continue
          ;;
      esac

      n=$((n + 1))
      desired="$AI_TEMP/desired.$n"
      merged="$AI_TEMP/merged.$n"
      if [[ "$kind" == "managed" && \
            ( "$action" == "CREATE" || "$action" == "REPLACE" ) ]]; then
        final_source="$merged"
      else
        final_source="$desired"
      fi
      backup_rel=".agentic/backups/$backup_name/$dst"
      case "$action" in
        CREATE)
          expected="$(ai_hash_file "$final_source" 2>/dev/null || true)"
          printf 'PLAN|CREATE|%s|%s|-|-\n' "$dst" "$expected"
          ;;
        REPLACE)
          expected="$(ai_hash_file "$final_source" 2>/dev/null || true)"
          backup_digest="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
          printf 'PLAN|REPLACE|%s|%s|%s|%s\n' "$dst" "$expected" \
            "$backup_rel" "${backup_digest:--}"
          ;;
        NOOP)
          printf 'PLAN|NOOP|%s|-|-|-\n' "$dst"
          ;;
        *)
          printf 'PLAN|%s|%s|-|-|-\n' "$action" "$dst"
          ;;
      esac
    done

    if [[ "$hooks_enabled" == "1" ]]; then
      while IFS= read -r name; do
        hook_src="$root/framework/hooks/$name"
        hash="$(ai_hash_file "$hook_src" 2>/dev/null || true)"
        printf 'HOOKSOURCE|%s|%s\n' "$name" "$hash"
      done < <(ai_hook_names)
    fi

    if [[ "$clear_integrations" == "1" || -n "$integrations_csv" ]]; then
      doc="$target/.agentic/INTEGRATIONS.md"
      created=0
      [[ -f "$doc" ]] || created=1
      expected="$(ai_hash_file "$integrations_expected" 2>/dev/null || true)"
      backup_rel="-"
      backup_digest="-"
      # Apply backs up an existing state file only when it will be removed or
      # replaced with different bytes. Do not require a backup otherwise.
      if [[ "$created" == "0" ]] && \
         { [[ "$clear_integrations" == "1" ]] || ! cmp -s "$integrations_expected" "$doc"; }; then
        backup_rel=".agentic/backups/$backup_name/.agentic/INTEGRATIONS.md"
        backup_digest="$(ai_hash_file "$doc" 2>/dev/null || true)"
        backup_digest="${backup_digest:--}"
      fi
      printf 'STATE|INTEGRATIONS|%s|%d|%s|%s\n' "$backup_rel" "$created" \
        "${expected:--}" "$backup_digest"
    fi
    if [[ -n "$skills_csv" || -f "$target/.agentic/SKILLS.md" ]]; then
      doc="$target/.agentic/SKILLS.md"
      created=0
      expected=""
      backup_rel="-"
      backup_digest="-"
      if [[ -n "$skills_csv" ]]; then
        [[ -f "$doc" ]] || created=1
        expected="$(ai_hash_file "$skills_expected" 2>/dev/null || true)"
        # Apply backs up an existing state file only when it will be removed or
        # replaced with different bytes. Do not require a backup otherwise.
        if [[ "$created" == "0" ]] && ! cmp -s "$skills_expected" "$doc"; then
          backup_rel=".agentic/backups/$backup_name/.agentic/SKILLS.md"
          backup_digest="$(ai_hash_file "$doc" 2>/dev/null || true)"
          backup_digest="${backup_digest:--}"
        fi
      elif [[ -f "$doc" ]]; then
        # A profile without skills clears stale advisory state. Recovery can
        # restore the backed-up document if the interrupted apply removed it.
        expected="-"
        backup_rel=".agentic/backups/$backup_name/.agentic/SKILLS.md"
        backup_digest="$(ai_hash_file "$doc" 2>/dev/null || true)"
        backup_digest="${backup_digest:--}"
      fi
      printf 'STATE|SKILLS|%s|%d|%s|%s\n' "$backup_rel" "$created" \
        "${expected:--}" "$backup_digest"
    fi
  } > "$out" || return 1
  printf '%s\n' "$out"
}

ai_rollback() {
  local target="$1" backup_dir="$2" backup rel i name
  ai_error "installation failed; rolling back"

  for backup in ${AI_BACKUPS[@]+"${AI_BACKUPS[@]}"}; do
    rel="${backup#$backup_dir/}"
    if [[ -f "$backup" ]]; then
      if cp -p "$backup" "$target/$rel"; then
        rm -f "$backup" || ai_warn "could not remove backup copy for $rel"
      else
        ai_warn "could not restore $rel"
      fi
    fi
  done
  for rel in ${AI_CREATED[@]+"${AI_CREATED[@]}"}; do
    rm -f "$target/$rel" || ai_warn "could not remove created file $rel"
  done
  rm -f "$target/.agentic/.manifest.json.tmp.$$"
  for ((i = ${#AI_CREATED_DIRS[@]} - 1; i >= 0; i--)); do
    rmdir "${AI_CREATED_DIRS[$i]}" 2>/dev/null || true
  done

  for name in ${AI_HOOK_CREATED[@]+"${AI_HOOK_CREATED[@]}"}; do
    local hook_dir
    hook_dir="$(ai_hook_dir "$target")" || continue
    rm -f "$hook_dir/$name" "$hook_dir/$name.agentic-init-framework" \
      "$hook_dir/$name.agentic-init-user" || ai_warn "could not remove hook $name"
  done
  local rec owner
  for rec in ${AI_HOOK_PLAN[@]+"${AI_HOOK_PLAN[@]}"}; do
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
  ai_journal_remove "$target"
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
  local doc tmpdoc backed manifest_tmp manifest_hash journal_lines transaction_id
  local skill_record skill_id planned_skills filtered_skills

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

  # Only record skills whose SKILL.md actually appears in the final plan. The
  # plan-time profile check normally guarantees this; the filter is a
  # defense-in-depth guard against phantom manifest entries (AEF-015).
  if [[ -n "$skills_csv" ]]; then
    planned_skills=","
    for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
      IFS='|' read -r action kind dst src reason <<< "$record"
      case "$action" in
        CREATE|REPLACE|NOOP) ;;
        *) continue ;;
      esac
      [[ "$dst" == .agents/skills/*/SKILL.md ]] || continue
      skill_id="${dst#.agents/skills/}"
      skill_id="${skill_id%%/*}"
      planned_skills="${planned_skills}${skill_id},"
    done
    filtered_skills=""
    while IFS= read -r skill_record; do
      [[ -n "$skill_record" ]] || continue
      skill_id="${skill_record%%|*}"
      if [[ "$planned_skills" != *",$skill_id,"* ]]; then
        ai_warn "skill $skill_id is not in the final plan; not recording it"
        continue
      fi
      filtered_skills="${filtered_skills:+$filtered_skills,}$skill_record"
    done < <(ai_skill_csv_records "$skills_csv")
    skills_csv="$filtered_skills"
  fi

  [[ -f "$state_dir/manifest.json" ]] && AI_MANIFEST_EXISTED=1
  backup_name="$(ai_backup_name)"
  backup_dir="$(ai_backup_root "$target")/$backup_name"
  AI_BACKUP_DIR_EXISTED=0
  [[ -d "$backup_dir" ]] && AI_BACKUP_DIR_EXISTED=1
  AI_STATE_DIR_EXISTED=0
  [[ -e "$state_dir" || -L "$state_dir" ]] && AI_STATE_DIR_EXISTED=1

  # Publish the complete reverse plan before the first mutation. SIGKILL cannot
  # be trapped, but it cannot erase this journal either.
  journal_lines="$(ai_journal_build_lines "$root" "$target" "$backup_name" \
    "$skills_csv" "$integrations_csv" "$clear_integrations" "$HOOKS_ENABLED")" || return 1
  transaction_id="$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null || printf 'unknown-time')-$$"
  ai_journal_write "$target" "$journal_lines" "$transaction_id" prepared || return 1
  ai_journal_set_field "$target" status applying || return 1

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

  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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
    # Reuse the document staged for the journal so the written bytes always
    # match the digest recorded before the transaction was published.
    tmpdoc="$AI_TEMP/state-integrations-expected"
    if [[ ! -f "$tmpdoc" ]]; then
      tmpdoc="$AI_TEMP/integrations-doc"
      ai_write_integrations_doc "$target" "$root" "$integrations_csv" "$tmpdoc" >/dev/null || {
        ai_rollback "$target" "$backup_dir"; return $?;
      }
    fi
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

  # Add skills to manifest from installed skill entries. Each record carries
  # its own enabled state, so a disabled skill stays disabled across updates.
  if [[ -n "$skills_csv" ]]; then
    local skill_record
    while IFS= read -r skill_record; do
      [[ -n "$skill_record" ]] || continue
      ai_manifest_add_skill "$skill_record"
    done < <(ai_skill_csv_records "$skills_csv")
  else
    # Default: all skills in plan (backward compatible)
    local skill_dst
    for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
      IFS='|' read -r action kind dst src reason <<< "$record"
      if [[ "$action" != "INTEGRATION" && "$dst" == .agents/skills/*/SKILL.md ]]; then
        skill_dst="${dst#.agents/skills/}"
        skill_dst="${skill_dst%%/*}"
        ai_manifest_add_skill "$skill_dst" "true"
      fi
    done
  fi

  # Write skills advisory document with the same enabled states as the manifest.
  if [[ -n "$skills_csv" ]]; then
    doc="$state_dir/SKILLS.md"
    # Reuse the staged document whose hash was recorded in the journal.
    tmpdoc="$AI_TEMP/state-skills-expected"
    if [[ ! -f "$tmpdoc" ]]; then
      tmpdoc="$AI_TEMP/skills-doc"
      ai_write_skills_doc "$target" "$root" "$skills_csv" "$tmpdoc" >/dev/null || {
        ai_rollback "$target" "$backup_dir"; return $?;
      }
    fi
    if [[ -f "$doc" ]]; then
      if ! cmp -s "$tmpdoc" "$doc"; then
        backed="$(ai_create_backup "$target" ".agentic/SKILLS.md" "$backup_dir")" || {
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
      AI_CREATED+=(".agentic/SKILLS.md")
    fi
  elif [[ -f "$state_dir/SKILLS.md" ]]; then
    # The selected profile installs no skills. Remove stale advisory state
    # rather than leaving phantom skill documentation behind.
    backed="$(ai_create_backup "$target" ".agentic/SKILLS.md" "$backup_dir")" || {
      ai_rollback "$target" "$backup_dir"; return $?;
    }
    AI_BACKUPS+=("$backed")
    rm -f "$state_dir/SKILLS.md" || { ai_rollback "$target" "$backup_dir"; return $?; }
  fi

  ai_manifest_stage "$target" "$version" "$profile" "$date" "$installed_at" > "$AI_TEMP/manifest-stage-path" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }
  manifest_tmp="$(cat "$AI_TEMP/manifest-stage-path")"
  manifest_hash="$(ai_hash_file "$manifest_tmp")" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }
  ai_journal_set_field "$target" commit_hash "$manifest_hash" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }
  ai_journal_set_field "$target" manifest_hash "$manifest_hash" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }
  ai_manifest_commit "$target" "$manifest_tmp" || {
    ai_rollback "$target" "$backup_dir"; return $?;
  }
  # The manifest hash is the commit proof; a failure to mark the journal
  # committed after the rename must never trigger a rollback of a committed install.
  ai_journal_set_field "$target" status committed || \
    ai_warn "could not mark transaction committed; recovery will use the manifest digest"
  ai_journal_remove "$target" || ai_warn "could not remove transaction journal"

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

# ai_canonical_path expects a directory. Resolve the parent and append the
# final component so existing files can be containment-checked too.
ai_canonical_entry_path() {
  local path="$1" parent base physical
  parent="$(dirname "$path")"
  base="$(basename "$path")"
  physical="$(ai_canonical_path "$parent")" || return 1
  printf '%s/%s\n' "$physical" "$base"
}

# Resolve a journal path and prove it stays inside the allowed target subtree.
# Both lexical traversal and symlink redirection are rejected before recovery
# performs any mutation.
ai_journal_path_contained() {
  local target="$1" rel="$2" allowed_root="${3:-.}"
  local allowed_real candidate
  ai_safe_relative "$rel" || return 1
  ai_recorded_path_has_symlink "$target" "$rel" && return 1
  allowed_real="$(ai_canonical_path "$target/$allowed_root")" || return 1
  candidate="$(ai_canonical_entry_path "$target/$rel")" || return 1
  [[ "$candidate" == "$allowed_real" || "$candidate" == "$allowed_real/"* ]] || return 1
  return 0
}

ai_journal_backup_path_valid() {
  local target="$1" backup_dir="$2" rel="$3"
  [[ "$rel" == "$backup_dir/"* ]] || return 1
  ai_journal_path_contained "$target" "$rel" "$backup_dir"
}

ai_journal_invalid() {
  ai_error "invalid transaction journal: $*"
  return "$AI_EXIT_VALIDATION"
}

# Fail-closed validation of the entire journal before a single recovery write.
# A malicious or malformed journal must not be able to delete or overwrite any
# file outside the target, or any file at all through an unverified path.
ai_journal_validate() {
  local target="$1" journal schema status commit_hash manifest_hash backup_dir
  local backup_dir_existed manifest_existed state_dir_existed hooks_enabled
  local kind action dst expected backup_rel backup_digest created extra name hash field value manifest

  journal="$(ai_transaction_path "$target")"
  [[ -f "$journal" && ! -L "$journal" ]] || {
    ai_journal_invalid "journal is missing or is a symlink: $journal"
    return $?
  }
  [[ ! -L "$target/.agentic" ]] || {
    ai_journal_invalid "state directory is a symlink: $target/.agentic"
    return $?
  }
  # Manifest provenance is never trusted through a symlink or a non-regular
  # path. This runs before any recovery mutation, including the committed fast
  # path, so a matching digest cannot launder an unsafe manifest.
  manifest="$target/.agentic/manifest.json"
  [[ ! -L "$manifest" ]] || {
    ai_journal_invalid "manifest is a symlink: $manifest"
    return $?
  }
  [[ ! -e "$manifest" || -f "$manifest" ]] || {
    ai_journal_invalid "manifest is not a regular file: $manifest"
    return $?
  }

  schema="$(ai_journal_read_field "$target" schema)"
  [[ "$schema" == "$AI_JOURNAL_SCHEMA" ]] || {
    ai_journal_invalid "unsupported schema '$schema'"
    return $?
  }
  [[ -n "$(ai_journal_read_field "$target" id)" ]] || {
    ai_journal_invalid "transaction id is missing"
    return $?
  }
  status="$(ai_journal_read_field "$target" status)"
  case "$status" in
    prepared|applying|committed) ;;
    *)
      ai_journal_invalid "unknown status '$status'"
      return $?
      ;;
  esac
  commit_hash="$(ai_journal_read_field "$target" commit_hash)"
  [[ -z "$commit_hash" || "$commit_hash" =~ ^[0-9a-f]{64}$ ]] || {
    ai_journal_invalid "commit_hash is not a SHA-256 digest"
    return $?
  }
  manifest_hash="$(ai_journal_read_field "$target" manifest_hash)"
  [[ -z "$manifest_hash" || "$manifest_hash" =~ ^[0-9a-f]{64}$ ]] || {
    ai_journal_invalid "manifest_hash is not a SHA-256 digest"
    return $?
  }

  backup_dir="$(ai_journal_read_field "$target" backup_dir)"
  if [[ ! "$backup_dir" =~ ^\.agentic/backups/[^/]+$ ]]; then
    ai_journal_invalid "unsafe backup_dir '$backup_dir'"
    return $?
  fi
  if ! ai_journal_path_contained "$target" "$backup_dir" "."; then
    ai_journal_invalid "backup_dir escapes the target: $backup_dir"
    return $?
  fi

  for field in backup_dir_existed manifest_existed state_dir_existed hooks_enabled; do
    value="$(ai_journal_read_field "$target" "$field")"
    [[ "$value" == "0" || "$value" == "1" ]] || {
      ai_journal_invalid "$field must be 0 or 1"
      return $?
    }
  done

  while IFS='|' read -r kind action dst expected backup_rel backup_digest extra; do
    [[ "$kind" == "PLAN" ]] || continue
    [[ -z "$extra" ]] || {
      ai_journal_invalid "PLAN record has extra fields"
      return $?
    }
    [[ -z "$backup_digest" || "$backup_digest" == "-" || "$backup_digest" =~ ^[0-9a-f]{64}$ ]] || {
      ai_journal_invalid "invalid backup digest for $dst"
      return $?
    }
    if [[ "$backup_rel" == "-" && -n "$backup_digest" && "$backup_digest" != "-" ]]; then
      ai_journal_invalid "backup digest without backup for $dst"
      return $?
    fi
    case "$action" in
      CREATE|REPLACE|NOOP|ORPHAN_REMOVE|ORPHAN_STRIP) ;;
      *)
        ai_journal_invalid "unknown PLAN action '$action'"
        return $?
        ;;
    esac
    if [[ "$dst" == "." || "$dst" == ./* || "$dst" == .agentic/* ]]; then
      ai_journal_invalid "unsafe journal path '$dst'"
      return $?
    fi
    if ! ai_safe_relative "$dst"; then
      ai_journal_invalid "unsafe journal path '$dst'"
      return $?
    fi
    if ai_recorded_path_has_symlink "$target" "$dst"; then
      ai_journal_invalid "symlinked journal path '$dst'"
      return $?
    fi
    [[ "$expected" =~ ^[0-9a-f]{64}$ || "$expected" == "-" || -z "$expected" ]] || {
      ai_journal_invalid "invalid expected hash for $dst"
      return $?
    }
    case "$action" in
      CREATE)
        if [[ ! "$expected" =~ ^[0-9a-f]{64}$ || "$backup_rel" != "-" ]]; then
          ai_journal_invalid "CREATE needs a hash and no backup: $dst"
          return $?
        fi
        ;;
      REPLACE)
        if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
          ai_journal_invalid "REPLACE needs a post-write hash: $dst"
          return $?
        fi
        if ! ai_journal_backup_path_valid "$target" "$backup_dir" "$backup_rel"; then
          ai_journal_invalid "unsafe journal backup path '$backup_rel'"
          return $?
        fi
        ;;
      ORPHAN_REMOVE|ORPHAN_STRIP)
        if [[ "$expected" != "-" && ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
          ai_journal_invalid "invalid orphan hash for $dst"
          return $?
        fi
        if ! ai_journal_backup_path_valid "$target" "$backup_dir" "$backup_rel"; then
          ai_journal_invalid "unsafe journal backup path '$backup_rel'"
          return $?
        fi
        ;;
      NOOP)
        if [[ "$expected" != "-" || "$backup_rel" != "-" ]]; then
          ai_journal_invalid "NOOP must not carry a hash or backup: $dst"
          return $?
        fi
        ;;
    esac
  done < "$journal"

  while IFS='|' read -r kind dst backup_rel created expected backup_digest extra; do
    [[ "$kind" == "STATE" ]] || continue
    [[ -z "$extra" ]] || {
      ai_journal_invalid "STATE record has extra fields"
      return $?
    }
    [[ -z "$backup_digest" || "$backup_digest" == "-" || "$backup_digest" =~ ^[0-9a-f]{64}$ ]] || {
      ai_journal_invalid "invalid state backup digest for $dst"
      return $?
    }
    if [[ "$backup_rel" == "-" && -n "$backup_digest" && "$backup_digest" != "-" ]]; then
      ai_journal_invalid "state backup digest without backup for $dst"
      return $?
    fi
    case "$dst" in
      INTEGRATIONS|SKILLS) ;;
      *)
        ai_journal_invalid "unknown journal state file '$dst'"
        return $?
        ;;
    esac
    [[ "$created" == "0" || "$created" == "1" ]] || {
      ai_journal_invalid "STATE created flag must be 0 or 1"
      return $?
    }
    [[ -z "$expected" || "$expected" == "-" || "$expected" =~ ^[0-9a-f]{64}$ ]] || {
      ai_journal_invalid "invalid state hash for $dst"
      return $?
    }
    if [[ "$backup_rel" != "-" ]] && \
       ! ai_journal_backup_path_valid "$target" "$backup_dir" "$backup_rel"; then
      ai_journal_invalid "unsafe state backup path '$backup_rel'"
      return $?
    fi
  done < "$journal"

  while IFS='|' read -r kind name hash extra; do
    [[ "$kind" == "HOOKSOURCE" ]] || continue
    [[ -z "$extra" ]] || {
      ai_journal_invalid "HOOKSOURCE record has extra fields"
      return $?
    }
    [[ -n "$name" && "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != "." && "$name" != ".." ]] || {
      ai_journal_invalid "unsafe journal hook name '$name'"
      return $?
    }
    [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || {
      ai_journal_invalid "invalid hook hash for $name"
      return $?
    }
  done < "$journal"

  return 0
}

# Restore a verified backup without consuming it. The backup is deliberately
# left in place on every failure so a later recovery attempt can retry and so
# the original bytes remain available for manual inspection.
ai_recovery_restore_backup() {
  local target="$1" dst="$2" backup="$3" backup_hash="$4"
  local dest="$target/$dst" dest_dir tmp="" current

  [[ -f "$backup" && -n "$backup_hash" ]] || return 1
  [[ -L "$dest" ]] && return 1
  dest_dir="$(dirname "$dest")"
  mkdir -p "$dest_dir" || return 1
  # mktemp creates a fresh file in the destination directory. It never removes
  # an existing path, and same-directory placement keeps the rename atomic.
  tmp="$(mktemp "$dest_dir/.agentic-recovery.XXXXXX" 2>/dev/null)" || return 1
  if ! cp -p "$backup" "$tmp"; then
    rm -f "$tmp" 2>/dev/null || true
    return 1
  fi
  current="$(ai_hash_file "$tmp" 2>/dev/null || true)"
  if [[ "$current" != "$backup_hash" ]]; then
    rm -f "$tmp" 2>/dev/null || true
    return 1
  fi
  if ! mv "$tmp" "$dest"; then
    rm -f "$tmp" 2>/dev/null || true
    return 1
  fi
  # The move consumed our temporary file. Clear the path so cleanup can never
  # delete a replacement file created at the same name after the rename.
  tmp=""
  current="$(ai_hash_file "$dest" 2>/dev/null || true)"
  [[ "$current" == "$backup_hash" ]] || return 1
  return 0
}

# A missing backup is harmless only when the record was never reached and the
# original bytes are still at the destination. The recorded original digest
# proves that for new journals; legacy journals fall back to action-specific
# hashes from the pre-mutation plan.
ai_recovery_missing_backup_unprocessed() {
  local target="$1" dst="$2" action="$3" expected="$4" recorded="$5"
  local current=""
  [[ -f "$target/$dst" ]] || return 1
  current="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
  [[ -n "$current" ]] || return 1
  if [[ "$recorded" =~ ^[0-9a-f]{64}$ ]]; then
    [[ "$current" == "$recorded" ]]
    return
  fi
  # Legacy journals did not record the original digest. Only ORPHAN_REMOVE
  # has an unambiguous original hash in its expected field; anything else
  # needs manual resolution when its backup is missing.
  case "$action" in
    ORPHAN_REMOVE) [[ "$current" == "$expected" ]] ;;
    *) return 1 ;;
  esac
}

ai_recovery_backups_pending() {
  local dir="$1"
  [[ -d "$dir" ]] || return 1
  find "$dir" \( -type f -o -type l \) -print -quit 2>/dev/null | grep -q .
}

# Reverse an interrupted apply using only the persistent journal. This never
# trusts signal delivery and never deletes a user-modified file that does not
# match the hash recorded in the pre-mutation plan.
ai_transaction_recover() {
  local target="$1" journal status commit_hash manifest_hash manifest current_hash
  local kind action dst expected backup_rel backup rel created backup_hash recorded_backup_hash effective
  local hooks_enabled name hash manifest_existed backup_dir backup_dir_existed
  local state_dir_existed state_name state_rel state_expected dirs="" rc=0 incomplete=0 preserved=0

  journal="$(ai_transaction_path "$target")"
  if [[ ! -f "$journal" ]]; then
    local pending_rc=0
    ai_transaction_pending "$target" || pending_rc=$?
    if [[ "$pending_rc" == "$AI_EXIT_VALIDATION" ]]; then
      return "$pending_rc"
    fi
    if [[ "$pending_rc" == "0" ]]; then
      # Only a temporary journal exists, so the complete reverse plan was never
      # published and no apply write could have started.
      find "$target/.agentic" -maxdepth 1 -type f -name '.TRANSACTION.tmp.*' \
        -delete 2>/dev/null || true
      rmdir "$target/.agentic" 2>/dev/null || true
      ai_log "recovery: cleared interrupted journal write; no apply had started"
      return 0
    fi
    ai_log "no pending transaction at $target"
    return 0
  fi

  # Validate every path before any mutation. A malformed journal is never
  # partially applied, even if a later record would be harmless.
  ai_journal_validate "$target" || return $?

  status="$(ai_journal_read_field "$target" status)"
  commit_hash="$(ai_journal_read_field "$target" commit_hash)"
  manifest_hash="$(ai_journal_read_field "$target" manifest_hash)"
  manifest="$target/.agentic/manifest.json"
  if [[ -n "$commit_hash" && -f "$manifest" && ! -L "$manifest" ]]; then
    current_hash="$(ai_hash_file "$manifest" 2>/dev/null || true)"
    if [[ "$current_hash" == "$commit_hash" ]]; then
      ai_journal_remove "$target"
      ai_log "recovery: transaction was atomically committed; journal cleared"
      return 0
    fi
  fi
  if [[ "$status" == "committed" ]]; then
    ai_error "journal is marked committed but the manifest digest does not match; refusing automatic rollback"
    return "$AI_EXIT_VALIDATION"
  fi

  ai_warn "recovering interrupted transaction at $target"

  while IFS='|' read -r kind action dst expected backup_rel recorded_backup_hash _; do
    [[ "$kind" == "PLAN" ]] || continue
    dirs="${dirs}${dirs:+\n}$(dirname "$dst")"
    case "$action" in
      CREATE)
        if [[ -f "$target/$dst" ]]; then
          current_hash="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
          if [[ -n "$expected" && "$current_hash" == "$expected" ]]; then
            rm -f "$target/$dst" || { rc=1; incomplete=1; }
          else
            ai_warn "preserving unmatched file after interrupted create: $dst"
            preserved=1
          fi
        fi
        ;;
      REPLACE|ORPHAN_REMOVE|ORPHAN_STRIP)
        backup="$target/$backup_rel"
        if [[ "$backup_rel" == "-" || ! -f "$backup" ]]; then
          if ai_recovery_missing_backup_unprocessed "$target" "$dst" "$action" \
             "$expected" "$recorded_backup_hash"; then
            ai_warn "skipping unprocessed record with no backup: $dst"
            continue
          fi
          ai_error "missing required backup for $dst; preserving journal and remaining backups"
          rc=1; incomplete=1
          continue
        fi
        backup_hash="$(ai_hash_file "$backup" 2>/dev/null || true)"
        if [[ -z "$backup_hash" ]]; then
          ai_error "cannot hash backup for $dst; preserving backup and journal"
          rc=1; incomplete=1
          continue
        fi
        if [[ -n "$recorded_backup_hash" && "$recorded_backup_hash" != "-" && \
              "$backup_hash" != "$recorded_backup_hash" ]]; then
          ai_error "backup digest mismatch for $dst; preserving backup and journal"
          rc=1; incomplete=1
          continue
        fi
        effective="$expected"
        # Legacy journals used '-' here. Falling back to the backup hash still
        # protects edits made after the interruption.
        [[ "$effective" =~ ^[0-9a-f]{64}$ ]] || effective="$backup_hash"
        [[ -n "$effective" && -n "$backup_hash" ]] || {
          ai_error "cannot verify backup for $dst; preserving backup and journal"
          rc=1; incomplete=1
          continue
        }
        if [[ -f "$target/$dst" ]]; then
          current_hash="$(ai_hash_file "$target/$dst" 2>/dev/null || true)"
          if [[ "$current_hash" != "$effective" && "$current_hash" != "$backup_hash" ]]; then
            case "$action" in
              REPLACE)       ai_warn "preserving user-modified file after interrupted replace: $dst" ;;
              ORPHAN_REMOVE) ai_warn "preserving user-modified file after interrupted orphan removal: $dst" ;;
              ORPHAN_STRIP)  ai_warn "preserving user-modified file after interrupted orphan strip: $dst" ;;
            esac
            # The backup is the only copy of the pre-transaction bytes. Keep it.
            preserved=1
            continue
          fi
        fi
        if ai_recovery_restore_backup "$target" "$dst" "$backup" "$backup_hash"; then
          rm -f "$backup" || {
            ai_warn "could not remove verified backup copy for $dst"
            rc=1; incomplete=1
          }
        else
          ai_error "could not restore and verify $dst; preserving backup and journal"
          rc=1; incomplete=1
        fi
        ;;
    esac
  done < "$journal"

  while IFS='|' read -r kind state_name backup_rel created state_expected recorded_backup_hash _; do
    [[ "$kind" == "STATE" ]] || continue
    state_rel=".agentic/$state_name.md"
    if ai_recorded_path_has_symlink "$target" "$state_rel"; then
      ai_warn "skipping symlinked journal state path: $state_rel"
      rc=1; incomplete=1
      continue
    fi
    backup="$target/$backup_rel"
    backup_hash=""
    if [[ "$backup_rel" != "-" ]]; then
      if [[ ! -f "$backup" ]]; then
        if ai_recovery_missing_backup_unprocessed "$target" "$state_rel" STATE \
           "$state_expected" "$recorded_backup_hash"; then
          ai_warn "skipping unprocessed state record with no backup: $state_rel"
          continue
        fi
        ai_error "missing required backup for $state_rel; preserving journal and remaining backups"
        rc=1; incomplete=1
        continue
      fi
      backup_hash="$(ai_hash_file "$backup" 2>/dev/null || true)"
      if [[ -z "$backup_hash" ]]; then
        ai_error "cannot hash backup for $state_rel; preserving backup and journal"
        rc=1; incomplete=1
        continue
      fi
      if [[ -n "$recorded_backup_hash" && "$recorded_backup_hash" != "-" && \
            "$backup_hash" != "$recorded_backup_hash" ]]; then
        ai_error "state backup digest mismatch for $state_rel; preserving backup and journal"
        rc=1; incomplete=1
        continue
      fi
    fi
    effective="$state_expected"
    [[ "$effective" =~ ^[0-9a-f]{64}$ ]] || effective="$backup_hash"

    if [[ -f "$target/$state_rel" ]]; then
      current_hash="$(ai_hash_file "$target/$state_rel" 2>/dev/null || true)"
      if [[ -n "$effective" && "$current_hash" != "$effective" && \
            "$current_hash" != "$backup_hash" ]]; then
        ai_warn "preserving user-modified state file after interrupted apply: $state_rel"
        preserved=1
        continue
      fi
      if [[ -z "$effective" ]]; then
        ai_warn "preserving state file with no recorded hash: $state_rel"
        preserved=1
        continue
      fi
    fi

    if [[ "$backup_rel" != "-" && -n "$backup_hash" ]]; then
      if ai_recovery_restore_backup "$target" "$state_rel" "$backup" "$backup_hash"; then
        rm -f "$backup" || {
          ai_warn "could not remove verified backup copy for $state_rel"
          rc=1; incomplete=1
        }
      else
        ai_error "could not restore and verify $state_rel; preserving backup and journal"
        rc=1; incomplete=1
      fi
    elif [[ "$created" == "1" && -f "$target/$state_rel" ]]; then
      if [[ -n "$effective" && "$current_hash" == "$effective" ]]; then
        rm -f "$target/$state_rel" || { rc=1; incomplete=1; }
      else
        ai_warn "preserving user-modified state file after interrupted create: $state_rel"
        preserved=1
      fi
    fi
  done < "$journal"

  hooks_enabled="$(ai_journal_read_field "$target" hooks_enabled)"
  if [[ "$hooks_enabled" == "1" ]]; then
    while IFS='|' read -r kind name hash _; do
      [[ "$kind" == "HOOKSOURCE" ]] || continue
      ai_hook_remove "$target" "$name" "$hash" 1 || { rc=1; incomplete=1; }
    done < "$journal"
  fi

  # Never remove a manifest whose provenance cannot be proven. A generated
  # manifest is deleted only when the transaction recorded and still verifies
  # its digest. Anything else needs manual resolution.
  manifest_existed="$(ai_journal_read_field "$target" manifest_existed)"
  if [[ "$manifest_existed" == "0" && -f "$manifest" && ! -L "$manifest" ]]; then
    if [[ -z "$manifest_hash" ]]; then
      ai_warn "preserving manifest with no recorded provenance; manual resolution required: $manifest"
      rc=1; incomplete=1
    else
      current_hash="$(ai_hash_file "$manifest" 2>/dev/null || true)"
      if [[ "$current_hash" == "$manifest_hash" ]]; then
        rm -f "$manifest" || { rc=1; incomplete=1; }
      else
        ai_warn "preserving user-modified or unexpected manifest; manual resolution required: $manifest"
        rc=1; incomplete=1
      fi
    fi
  elif [[ "$manifest_existed" == "0" && -L "$manifest" ]]; then
    ai_warn "preserving symlinked manifest; manual resolution required: $manifest"
    rc=1; incomplete=1
  fi

  backup_dir="$(ai_journal_read_field "$target" backup_dir)"
  backup_dir_existed="$(ai_journal_read_field "$target" backup_dir_existed)"
  if [[ "$backup_dir_existed" == "0" && "$backup_dir" == .agentic/backups/* ]]; then
    if ((incomplete)) || ai_recovery_backups_pending "$target/$backup_dir"; then
      ai_warn "preserving backup directory $backup_dir; unresolved recovery records remain"
      if ((incomplete == 0)) && ai_recovery_backups_pending "$target/$backup_dir"; then
        preserved=1
      fi
    else
      rm -rf "$target/$backup_dir" || { rc=1; incomplete=1; }
      dirs="${dirs}${dirs:+\n}.agentic/backups"
    fi
  fi

  state_dir_existed="$(ai_journal_read_field "$target" state_dir_existed)"
  if ((incomplete == 0)); then
    ai_journal_remove "$target" || { rc=1; incomplete=1; }
  fi

  if [[ "$state_dir_existed" == "0" ]]; then
    dirs="${dirs}${dirs:+\n}.agentic"
  fi
  if ((incomplete == 0)); then
    while IFS= read -r rel; do
      [[ -n "$rel" && "$rel" != "." ]] || continue
      [[ -d "$target/$rel" ]] || continue
      rmdir "$target/$rel" 2>/dev/null || true
    done < <(printf '%b\n' "$dirs" | sed '/^$/d' | LC_ALL=C sort -u | \
      awk '{print length($0), $0}' | LC_ALL=C sort -rn | cut -d' ' -f2-)
  fi

  if ((rc != 0 || incomplete != 0)); then
    ((rc != 0)) || rc=1
    ai_error "recovery incomplete; backup and journal preserved for manual resolution at $target"
    return "$rc"
  fi
  if ((preserved)); then
    ai_log "recovery: rollback complete; preserved user files and their backups remain at $target"
  else
    ai_log "recovery: rollback complete; no partial transaction remains"
  fi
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
  for backup in ${AI_BACKUPS[@]+"${AI_BACKUPS[@]}"}; do
    rel="${backup#$backup_dir/}"
    [[ -f "$backup" ]] && cp -p "$backup" "$target/$rel" || ai_warn "could not restore $rel"
  done
  for name in ${AI_HOOK_BACKUPS[@]+"${AI_HOOK_BACKUPS[@]}"}; do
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
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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
  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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
  for rel in .agentic/manifest.json .agentic/INTEGRATIONS.md .agentic/SKILLS.md; do
    [[ -f "$target/$rel" && ! -L "$target/$rel" ]] || continue
    backed="$(ai_create_backup "$target" "$rel" "$backup_dir")" || {
      ai_rollback_remove "$target" "$backup_dir"; ai_plan_cleanup; return $?;
    }
    AI_BACKUPS+=("$backed")
  done

  for record in ${AI_PLAN[@]+"${AI_PLAN[@]}"}; do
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

  rm -f "$target/.agentic/manifest.json" "$target/.agentic/INTEGRATIONS.md" \
    "$target/.agentic/SKILLS.md" || rc=1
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
