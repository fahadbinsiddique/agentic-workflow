#!/usr/bin/env bash
# shellcheck shell=bash
# Explicit installation profiles. A profile manifest is the authoritative file
# set for that profile; config/manifest.json remains the complete inventory.
# Validation cross-checks the two so they cannot silently drift. Read-only.

AI_PROFILE_SCHEMA=1
AI_PROFILE_IDS="minimal core full enterprise"

# CLI sets AI_ROOT. Unit tests and standalone sourcing fall back to the
# framework root implied by this file's location.
ai_profile_root() {
  if [[ -n "${AI_ROOT:-}" ]]; then
    printf '%s' "$AI_ROOT"
  else
    (cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
  fi
}

ai_profile_manifest_path() {
  printf '%s/profiles/%s.json\n' "$1" "$2"
}

ai_profile_names() {
  local root="$(ai_profile_root)" id
  for id in $AI_PROFILE_IDS; do
    [[ -s "$(ai_profile_manifest_path "$root" "$id")" ]] && printf '%s\n' "$id"
  done
}

# Resolve a profile from the registry, never from a hard-coded case statement.
ai_resolve_profile() {
  local id="$1" root manifest
  root="$(ai_profile_root)"
  manifest="$(ai_profile_manifest_path "$root" "$id")"
  [[ -s "$manifest" ]] || return 1
  grep -q '"schema": "1"' "$manifest" || return 1
  grep -qF "\"id\": \"$id\"" "$manifest" || return 1
  printf '%s\n' "$id"
}

# Print src|dst|kind|render for every entry in one profile manifest.
ai_profile_entries() {
  local root="$1" id="$2" manifest
  manifest="$(ai_profile_manifest_path "$root" "$id")"
  [[ -s "$manifest" ]] || {
    ai_error "missing profile manifest: profiles/$id.json"
    return 1
  }
  sed -n 's/.*{"entry":"\([^"]*\)".*/\1/p' "$manifest"
}

ai_profile_destinations() {
  local root="$1" id="$2"
  ai_profile_entries "$root" "$id" | cut -d'|' -f2
}

# Compare one profile's entries with the source inventory. Any mismatch is a
# validation failure: the install must never select a file the inventory does
# not declare, or omit a file the inventory assigns to that profile.
ai_validate_profiles() {
  local root="$1" inventory="$2" id file entries line line2 fields
  local src dst kind profiles render psrc pdst pkind prender
  local member found seen rc=0
  local adapters_line adapter declared_adapters expected_adapters adapter_seen
  local -a inventory_entries=() profile_entries=() adapter_entries=() profile_adapters=()

  while IFS= read -r line; do
    inventory_entries+=("$line")
  done < <(sed -n 's/.*{"entry":"\([^"]*\)".*/\1/p' "$inventory")

  for id in $AI_PROFILE_IDS; do
    file="$(ai_profile_manifest_path "$root" "$id")"
    if [[ ! -s "$file" ]]; then
      ai_error "missing or empty profile manifest: profiles/$id.json"
      rc=1
      continue
    fi
    if ! grep -q '"schema": "1"' "$file"; then
      ai_error "unsupported profile schema: profiles/$id.json"
      rc=1
    fi
    if ! grep -qF "\"id\": \"$id\"" "$file"; then
      ai_error "profile id does not match filename: profiles/$id.json"
      rc=1
    fi
    if ! grep -q '^  "label": "[^"]*"' "$file" || \
       ! grep -q '^  "description": "[^"]*"' "$file"; then
      ai_error "profile metadata incomplete: profiles/$id.json"
      rc=1
    fi

    entries="$(ai_profile_entries "$root" "$id")" || { rc=1; continue; }
    if [[ -z "$entries" ]]; then
      ai_error "profile has no entries: $id"
      rc=1
      continue
    fi

    # The `adapters` array is metadata, not documentation: it must name
    # exactly the adapter source trees represented in this profile. Empty
    # profiles must declare an empty array; full/enterprise must match their
    # adapter entries. This keeps the metadata from silently drifting.
    adapter_entries=()
    profile_adapters=()
    if ! grep -q '^  "adapters": \[.*\],$' "$file"; then
      ai_error "profile adapters metadata malformed: profiles/$id.json"
      rc=1
    else
      adapters_line="$(sed -n 's/^  "adapters": \[\(.*\)\],$/\1/p' "$file")"
      adapter_seen=""
      while IFS= read -r adapter; do
        adapter="${adapter#"${adapter%%[![:space:]]*}"}"
        adapter="${adapter%"${adapter##*[![:space:]]}"}"
        adapter="${adapter#\"}"
        adapter="${adapter%\"}"
        [[ -n "$adapter" ]] || continue
        case "$adapter" in
          claude-code|kilo-code|opencode) ;;
          *)
            ai_error "unknown profile adapter in $id: $adapter"
            rc=1
            ;;
        esac
        if grep -qFx -- "$adapter" <<< "$adapter_seen"; then
          ai_error "duplicate profile adapter in $id: $adapter"
          rc=1
        fi
        adapter_seen+="$adapter"$'\n'
        adapter_entries+=("$adapter")
      done < <(printf '%s\n' "$adapters_line" | tr ',' '\n')
    fi
    while IFS= read -r line; do
      case "$line" in
        adapters/*/*)
          adapter="${line#adapters/}"
          profile_adapters+=("${adapter%%/*}")
          ;;
      esac
    done <<< "$entries"
    declared_adapters="$(printf '%s\n' ${adapter_entries[@]+"${adapter_entries[@]}"} \
      | sed '/^$/d' | LC_ALL=C sort -u)"
    expected_adapters="$(printf '%s\n' ${profile_adapters[@]+"${profile_adapters[@]}"} \
      | sed '/^$/d' | LC_ALL=C sort -u)"
    if [[ "$declared_adapters" != "$expected_adapters" ]]; then
      ai_error "profile $id adapters metadata disagrees with its entries"
      rc=1
    fi

    profile_entries=()
    seen=""
    while IFS= read -r line; do
      IFS='|' read -r src dst kind render <<< "$line"
      fields="$(awk -F'|' '{print NF}' <<< "$line")"
      if [[ "$fields" != "4" || -z "$src" || -z "$dst" || -z "$kind" || -z "$render" ]]; then
        ai_error "malformed profile entry in $id: $line"
        rc=1
        continue
      fi
      if ! ai_safe_relative "$src" || ! ai_safe_relative "$dst"; then
        ai_error "unsafe profile path in $id: $src -> $dst"
        rc=1
        continue
      fi
      if [[ "$kind" != "managed" && "$kind" != "owned" ]]; then
        ai_error "unknown profile entry kind in $id: $kind"
        rc=1
      fi
      if [[ "$render" != "raw" && "$render" != "render" ]]; then
        ai_error "unknown profile render mode in $id: $render"
        rc=1
      fi
      if [[ ! -f "$root/$src" || ! -s "$root/$src" ]]; then
        ai_error "profile source missing or empty in $id: $src"
        rc=1
      fi
      if grep -qFx -- "$dst" <<< "$seen"; then
        ai_error "duplicate profile destination in $id: $dst"
        rc=1
      fi
      seen+="$dst"$'\n'
      profile_entries+=("$line")
    done <<< "$entries"

    # Every inventory entry assigned to this profile must appear, and every
    # profile entry must be assigned to this profile in the inventory.
    for line in ${inventory_entries[@]+"${inventory_entries[@]}"}; do
      IFS='|' read -r src dst kind profiles render <<< "$line"
      member=0
      case ",$profiles," in *",$id,"*) member=1 ;; esac
      found=0
      for line2 in ${profile_entries[@]+"${profile_entries[@]}"}; do
        IFS='|' read -r psrc pdst pkind prender <<< "$line2"
        [[ "$pdst" == "$dst" ]] || continue
        found=1
        if [[ "$psrc" != "$src" || "$pkind" != "$kind" || "$prender" != "$render" ]]; then
          ai_error "profile $id disagrees with inventory for $dst"
          rc=1
        fi
        break
      done
      if ((member == 1 && found == 0)); then
        ai_error "inventory assigns $dst to $id but its profile omits it"
        rc=1
      elif ((member == 0 && found == 1)); then
        ai_error "profile $id includes $dst but inventory does not assign it"
        rc=1
      fi
    done
  done

  # Profiles are cumulative: minimal ⊂ core ⊂ full ⊂ enterprise.
  # Every destination in the smaller profile must be present in the next one.
  local previous="" current
  for id in $AI_PROFILE_IDS; do
    [[ -n "$previous" ]] || { previous="$id"; continue; }
    while IFS= read -r current; do
      [[ -n "$current" ]] || continue
      if ! ai_profile_destinations "$root" "$id" | grep -qFx -- "$current"; then
        ai_error "$id omits $current from the $previous profile"
        rc=1
      fi
    done < <(ai_profile_destinations "$root" "$previous")
    previous="$id"
  done

  return "$rc"
}
