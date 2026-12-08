#!/usr/bin/env bash
# shellcheck shell=bash
# Skill registry and funnel. Skills are internal reusable procedures installed
# as .agents/skills/<id>/SKILL.md. They are NOT external tools and are always
# available when installed; --activate-skills only toggles enabled/disabled state
# in the manifest and writes an advisory document.

# Skill catalog. Each entry: id|label|description|category
# Categories: backend, frontend, ops, quality, security, general
AI_SKILLS=(
  "backend-api|Backend API Development|Design and implement backend endpoints, data models, auth, and service integration|backend"
  "code-review|Code Review|Independent diff review for correctness, regressions, security, and maintainability|quality"
  "database-migration|Database Migration|Safe schema and data changes with rollback|backend"
  "debugging|Debugging|Root-cause investigation and regression prevention|general"
  "feature-development|Feature Development|End-to-end feature delivery from context to handoff|general"
  "frontend-development|Frontend Development|UI components, pages, forms, accessibility, and API integration|frontend"
  "project-audit|Project Audit|Read-only onboarding and engineering audit|ops"
  "release-check|Release Check|Release, deployment, and rollback verification|ops"
  "security-audit|Security Audit|Security and privacy review with evidence|security"
)

# Print all skill IDs, one per line.
ai_skill_entries() {
  local skill
  for skill in ${AI_SKILLS[@]+"${AI_SKILLS[@]}"}; do
    printf '%s\n' "${skill%%|*}"
  done
}

# Validate a skill ID exists.
ai_skill_valid() {
  local id="$1" skill
  for skill in ${AI_SKILLS[@]+"${AI_SKILLS[@]}"}; do
    [[ "${skill%%|*}" == "$id" ]] && return 0
  done
  return 1
}

# Extract a field from a skill entry.
# index: 1=id, 2=label, 3=description, 4=category
ai_skill_field() {
  local id="$1" index="$2" skill
  for skill in ${AI_SKILLS[@]+"${AI_SKILLS[@]}"}; do
    if [[ "${skill%%|*}" == "$id" ]]; then
      cut -d'|' -f "$index" <<< "$skill"
      return 0
    fi
  done
  return 1
}

# Reject a symlink in any component of a framework-relative skill path.
ai_skill_source_path_is_plain() {
  local root="$1" rel="$2" current rest part
  current="$root"
  rest="$rel"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    current="$current/$part"
    [[ -L "$current" ]] && return 1
    if [[ "$rest" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
  done
  return 0
}

# Validate the YAML frontmatter required of every canonical SKILL.md.
# Unknown or corrupted metadata fails closed before any target is touched.
ai_validate_skill_metadata() {
  local file="$1" expected_id="$2"
  local line name="" description="" opened=0 closed=0 count=0
  while IFS= read -r line; do
    count=$((count + 1))
    if (( count > 40 )); then
      break
    fi
    if (( count == 1 )); then
      [[ "$line" == "---" ]] || return 1
      opened=1
      continue
    fi
    if [[ "$line" == "---" ]]; then
      closed=1
      break
    fi
    if [[ -z "$name" && "$line" == name:* ]]; then
      name="${line#name:}"
      name="${name# }"
      name="${name%"${name##*[![:space:]]}"}"
    elif [[ -z "$description" && "$line" == description:* ]]; then
      description="${line#description:}"
      description="${description# }"
      description="${description%"${description##*[![:space:]]}"}"
    fi
  done < "$file"
  (( opened == 1 && closed == 1 )) || return 1
  [[ "$name" == "$expected_id" ]] || return 1
  [[ -n "$description" && "$description" != ">" && "$description" != "|" ]] || return 1
  return 0
}

# Validate the canonical skill catalog against the actual source tree:
# every catalog ID has a plain directory and regular SKILL.md, every source
# directory is a known ID, and every SKILL.md carries valid metadata.
ai_validate_skills() {
  local root="$1" id dir entry base rc=0
  local skills_root="$root/framework/skills"

  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    if ! ai_skill_source_path_is_plain "$root" "framework/skills/$id/SKILL.md"; then
      ai_error "skill source path contains a symlink: framework/skills/$id"
      rc=1
      continue
    fi
    dir="$skills_root/$id"
    if [[ ! -d "$dir" ]]; then
      ai_error "skill directory missing: framework/skills/$id"
      rc=1
      continue
    fi
    if [[ ! -f "$dir/SKILL.md" || -L "$dir/SKILL.md" || ! -s "$dir/SKILL.md" ]]; then
      ai_error "skill metadata missing, empty, or symlinked: framework/skills/$id/SKILL.md"
      rc=1
      continue
    fi
    if ! ai_validate_skill_metadata "$dir/SKILL.md" "$id"; then
      ai_error "skill metadata is malformed for $id (expected name: $id and a description)"
      rc=1
    fi
  done < <(ai_skill_entries)

  for entry in "$skills_root"/*; do
    [[ -e "$entry" || -L "$entry" ]] || continue
    base="${entry##*/}"
    if [[ -L "$entry" ]]; then
      ai_error "symlinked skill entry is not allowed: framework/skills/$base"
      rc=1
      continue
    fi
    if [[ -f "$entry" ]]; then
      [[ "$base" == "README.md" ]] || {
        ai_error "unexpected file in framework/skills: $base"
        rc=1
      }
      continue
    fi
    if [[ ! -d "$entry" ]]; then
      ai_error "unexpected entry in framework/skills: $base"
      rc=1
      continue
    fi
    ai_skill_valid "$base" || {
      ai_error "unknown skill directory outside the canonical catalog: $base"
      rc=1
    }
  done
  return "$rc"
}

# Validate manifest skill destinations against the canonical catalog. This
# rejects traversal-like IDs, unknown IDs, and mismatched source/destination
# pairs before planning can record a phantom skill.
ai_validate_skill_entries() {
  local root="$1" manifest="$2" line src dst kind profiles render id rc=0
  while IFS= read -r line; do
    IFS='|' read -r src dst kind profiles render <<< "$line"
    case "$dst" in
      .agents/skills/README.md)
        if [[ "$src" != "framework/skills/README.md" || "$kind" != "owned" || "$render" != "raw" ]]; then
          ai_error "invalid skill manifest entry: $src -> $dst"
          rc=1
        fi
        ;;
      .agents/skills/*/SKILL.md)
        id="${dst#.agents/skills/}"
        id="${id%/SKILL.md}"
        if [[ -z "$id" || "$id" == */* ]]; then
          ai_error "unsafe skill destination in manifest: $dst"
          rc=1
          continue
        fi
        if ! ai_skill_valid "$id"; then
          ai_error "unknown skill id in manifest: $id"
          rc=1
          continue
        fi
        if [[ "$src" != "framework/skills/$id/SKILL.md" || "$kind" != "owned" || "$render" != "raw" ]]; then
          ai_error "skill manifest entry does not match the catalog: $src -> $dst"
          rc=1
        fi
        ;;
      .agents/skills/*)
        ai_error "unexpected skill destination in manifest: $dst"
        rc=1
        ;;
    esac
  done < <(sed -n 's/.*{"entry":"\([^"]*\)".*/\1/p' "$manifest")
  return "$rc"
}

# A CSV token may be either "id" (implicitly enabled) or "id|true|false".
# These helpers keep that internal representation consistent across the
# installer, advisory document, and interactive funnel.
ai_skill_record_id() {
  printf '%s' "${1%%|*}"
}

ai_skill_record_enabled() {
  local enabled="${1#*|}"
  [[ "$enabled" == "true" || "$enabled" == "false" ]] || enabled="true"
  printf '%s' "$enabled"
}

# Print id|enabled records, one per line, in stable input order.
ai_skill_csv_records() {
  local csv="$1" token id enabled
  local old_ifs="$IFS"
  IFS=','
  for token in $csv; do
    IFS="$old_ifs"
    [[ -n "$token" ]] || { IFS=','; continue; }
    id="$(ai_skill_record_id "$token")"
    enabled="$(ai_skill_record_enabled "$token")"
    ai_skill_valid "$id" && printf '%s|%s\n' "$id" "$enabled"
    IFS=','
  done
  IFS="$old_ifs"
}

# Print only IDs from a CSV that may contain id|enabled records.
ai_skill_csv_ids() {
  local csv="$1" token
  local old_ifs="$IFS"
  IFS=','
  for token in $csv; do
    IFS="$old_ifs"
    [[ -n "$token" ]] || { IFS=','; continue; }
    printf '%s\n' "$(ai_skill_record_id "$token")"
    IFS=','
  done
  IFS="$old_ifs"
}

# CLI output for --list-skills
ai_list_skills() {
  local root="$1" skill id label description category
  printf 'Available skills (installed by core/full/enterprise profiles):\n\n'
  for skill in ${AI_SKILLS[@]+"${AI_SKILLS[@]}"}; do
    IFS='|' read -r id label description category <<< "$skill"
    printf -- '- %s — %s\n' "$id" "$label"
    printf '    %s\n' "$description"
    printf '    Category: %s\n\n' "$category"
  done
  printf 'Select skills with: agentic-init --skills skill1,skill2 [TARGET]\n'
  printf 'Interactive funnel: agentic-init --activate-skills [TARGET]\n'
}

# Write the advisory skills document.
# Output format: .agentic/SKILLS.md
ai_write_skills_doc() {
  local target="$1" root="$2" skills_csv="$3" output="${4:-$target/.agentic/SKILLS.md}"
  local state_dir="$target/.agentic"
  local id label description category enabled

  # Only create state when writing the installed document itself. Callers that
  # stage a copy in the plan temp directory must not mutate the target before
  # the transaction journal has been published.
  if [[ "$output" == "$state_dir/SKILLS.md" ]]; then
    mkdir -p "$state_dir" || return 1
  fi
  {
    printf '# Installed Skills — Advisory\n\n'
    printf '> This file is generated by `agentic-init`. It records the enabled/disabled\n'
    printf '> state of each installed skill. It does not modify `AGENTS.md`, `TASKS.md`,\n'
    printf '> hooks, or quality gates. Canonical project rules always take precedence.\n\n'

    local record
    while IFS= read -r record; do
      [[ -n "$record" ]] || continue
      IFS='|' read -r id enabled <<< "$record"
      label="$(ai_skill_field "$id" 2)"
      description="$(ai_skill_field "$id" 3)"
      category="$(ai_skill_field "$id" 4)"
      printf '## %s — %s\n\n' "$id" "$label"
      printf -- '- %s\n' "$description"
      printf -- '- Category: %s\n' "$category"
      printf -- '- Enabled: %s\n\n' "$enabled"
    done < <(ai_skill_csv_records "$skills_csv")

    printf -- '---\n\n'
    printf 'External tool suggestions are never written here. Use `--list-integrations`\n'
    printf 'to inspect declaration-only options and `--with ID` to record an explicit\n'
    printf 'opt-in in `.agentic/INTEGRATIONS.md`.\n'
  } > "$output" || return 1
  return 0
}

# Print canonical skill IDs whose SKILL.md is actually installed as a regular
# file. Symlinked directories/files are ignored so the funnel cannot advertise
# phantom or redirected skills.
ai_installed_skill_ids() {
  local target="$1" dir id
  local skills_dir="$target/.agents/skills"
  [[ -d "$skills_dir" && ! -L "$skills_dir" ]] || return 0
  for dir in "$skills_dir"/*; do
    [[ -d "$dir" && ! -L "$dir" ]] || continue
    [[ -f "$dir/SKILL.md" && ! -L "$dir/SKILL.md" ]] || continue
    id="${dir##*/}"
    ai_skill_valid "$id" && printf '%s\n' "$id"
  done
  return 0
}

# Interactive skill activation funnel.
# Prompts for each skill (enable/disable/skip), shows contextual suggestions,
# writes .agentic/SKILLS.md, and atomically updates enabled states in an
# existing installed manifest. No --update is required to persist choices.
ai_activate_skills_funnel() {
  local root="$1" target="$2"
  local skill id label description category current_enabled choice new_enabled
  local updated_skills=() all_skills=() skills_csv=""

  # Activation requires an installed manifest. An advisory document written
  # without installed SKILL.md files would describe skills the target does not
  # have (AEF-015/AEF-009).
  if [[ ! -f "$target/.agentic/manifest.json" ]]; then
    ai_error "no installed manifest at $target; install the framework before activating skills"
    return 1
  fi

  # Read current skills from the manifest and keep only those whose SKILL.md is
  # actually present as a regular, non-symlinked file.
  local installed_lookup="" installed_id
  while IFS= read -r installed_id; do
    [[ -n "$installed_id" ]] || continue
    installed_lookup="${installed_lookup:+$installed_lookup,}$installed_id"
  done < <(ai_installed_skill_ids "$target")
  installed_lookup=",$installed_lookup,"

  while IFS='|' read -r id current_enabled; do
    [[ -n "$id" ]] || continue
    [[ "$installed_lookup" == *",$id,"* ]] || continue
    all_skills+=("$id|$current_enabled")
  done < <(ai_manifest_skills "$target")

  if [[ ${#all_skills[@]} -eq 0 ]]; then
    printf 'No installed skills were found in %s; nothing to activate.\n' "$target"
    return 0
  fi

  printf '\n=== Skill Activation Funnel ===\n'
  printf 'For each skill, choose: [E]nable, [D]isable, [S]kip (keep current), [Q]uit\n\n'

  for skill_entry in ${all_skills[@]+"${all_skills[@]}"}; do
    IFS='|' read -r id current_enabled <<< "$skill_entry"
    label="$(ai_skill_field "$id" 2)"
    description="$(ai_skill_field "$id" 3)"
    category="$(ai_skill_field "$id" 4)"

    printf 'Skill: %s — %s\n' "$id" "$label"
    printf '  %s\n' "$description"
    printf '  Category: %s\n' "$category"
    printf '  Current: %s\n' "$([ "$current_enabled" = "true" ] && echo "enabled" || echo "disabled")"

    while true; do
      printf '  Choice [E/D/S/Q]: '
      read -r choice
      case "${choice:-s}" in
        [Ee]) new_enabled="true"; break ;;
        [Dd]) new_enabled="false"; break ;;
        [Ss]) new_enabled="$current_enabled"; break ;;
        [Qq])
          printf '\nAborted. No changes written.\n'
          return 1
          ;;
        *) printf '  Invalid choice. Use E, D, S, or Q.\n' ;;
      esac
    done

    updated_skills+=("$id|$new_enabled")
    if [[ -z "$skills_csv" ]]; then
      skills_csv="$id|$new_enabled"
    else
      skills_csv="$skills_csv,$id|$new_enabled"
    fi
    printf '  → %s\n\n' "$([ "$new_enabled" = "true" ] && echo "enabled" || echo "disabled")"
  done

  ai_write_skills_doc "$target" "$root" "$skills_csv" || return 1
  ai_manifest_update_skill_states "$target" ${updated_skills[@]+"${updated_skills[@]}"} || return 1
  printf 'Skill activation complete. Updated .agentic/manifest.json and .agentic/SKILLS.md\n\n'
  return 0
}