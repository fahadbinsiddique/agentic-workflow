#!/usr/bin/env bash
# shellcheck shell=bash
# Read-only project detection. Reports evidence, confidence, and workspace
# layout. It never selects a stack, writes to the target, installs anything,
# follows symlinks, or treats detected evidence as a product decision.

# Shallow by default so large repositories stay cheap to inspect. Override with
# AI_DETECT_MAX_DEPTH only when a deeper, still read-only scan is wanted.
AI_DETECT_MAX_DEPTH="${AI_DETECT_MAX_DEPTH:-4}"

# Scratch state for one detection pass. Only in-memory Bash variables are used.
AI_DETECT_FILES=()
AI_DETECT_SCORE=0
AI_DETECT_EVIDENCE=""
AI_DETECT_IDS=()
AI_DETECT_LABELS=()
AI_DETECT_SCORES=()
AI_DETECT_EVIDENCES=()

ai_detection_registry_path() {
  printf '%s\n' "$1/config/detection.json"
}

ai_detection_entries() {
  local manifest="$1"
  [[ -s "$manifest" ]] || {
    ai_error "missing detection registry: $manifest"
    return 1
  }
  sed -n 's/.*{"rule":"\([^"]*\)".*/\1/p' "$manifest"
}

ai_detection_markers() {
  local manifest="$1"
  [[ -s "$manifest" ]] || {
    ai_error "missing detection registry: $manifest"
    return 1
  }
  sed -n 's/.*{"marker":"\([^"]*\)".*/\1/p' "$manifest"
}

ai_detection_record_field() {
  local record="$1" index="$2"
  cut -d'|' -f "$index" <<< "$record"
}

ai_detection_rule_field() {
  local root="$1" id="$2" index="$3" line
  while IFS= read -r line; do
    if [[ "${line%%|*}" == "$id" ]]; then
      ai_detection_record_field "$line" "$index"
      return 0
    fi
  done < <(ai_detection_entries "$(ai_detection_registry_path "$root")")
  return 1
}

ai_detection_marker_field() {
  local root="$1" id="$2" index="$3" line
  while IFS= read -r line; do
    if [[ "${line%%|*}" == "$id" ]]; then
      ai_detection_record_field "$line" "$index"
      return 0
    fi
  done < <(ai_detection_markers "$(ai_detection_registry_path "$root")")
  return 1
}

ai_detection_signal_pattern() {
  local signal="$1"
  if [[ "$signal" == *:* ]]; then
    printf '%s' "${signal%:*}"
  else
    printf '%s' "$signal"
  fi
}

ai_detection_signal_weight() {
  local signal="$1" weight="1"
  if [[ "$signal" == *:* ]]; then
    weight="${signal##*:}"
  fi
  [[ "$weight" =~ ^[0-9]+$ ]] || weight="1"
  printf '%s' "$weight"
}

# A signal may be a basename glob or a content hint such as
# package.json[workspaces]. Content hints are matched structurally (JSON keys,
# TOML tables, dependency lines) instead of as literal prose (AEF-010).
ai_detection_content_matches() {
  local file="$1" keyword="$2" base="${1##*/}"
  case "$base" in
    package.json)
      grep -Eq "\"$keyword\"[[:space:]]*:" "$file" 2>/dev/null
      ;;
    Cargo.toml)
      grep -Eq "^[[:space:]]*\\[$keyword\\][[:space:]]*(#.*)?$" "$file" 2>/dev/null
      ;;
    pyproject.toml)
      grep -v '^[[:space:]]*#' "$file" 2>/dev/null | \
        grep -Eq "(^|[[:space:]\"',\[])$keyword([[:space:]\"',\]=<>!~;]|$)"
      ;;
    requirements.txt)
      grep -Ev '^[[:space:]]*(#|$)' "$file" 2>/dev/null | \
        grep -Eq "^[[:space:]]*$keyword([[:space:]]|\\[|[<>=!~;]|$)"
      ;;
    docker-compose.yml|docker-compose.yaml)
      grep -Eq "(^|[[:space:]])image:[[:space:]]*[^#]*$keyword|^[[:space:]]*$keyword[[:space:]]*:" \
        "$file" 2>/dev/null
      ;;
    *)
      grep -Eq "(^|[^[:alnum:]_-])$keyword([^[:alnum:]_-]|$)" "$file" 2>/dev/null
      ;;
  esac
}

ai_detection_signal_matches() {
  local signal="$1" file="$2" pattern keyword base
  pattern="$(ai_detection_signal_pattern "$signal")"
  base="${file##*/}"

  if [[ "$pattern" == *"["*"]" ]]; then
    keyword="${pattern##*[}"
    keyword="${keyword%]}"
    pattern="${pattern%%[*}"
    [[ "$base" == $pattern ]] || return 1
    ai_detection_content_matches "$file" "$keyword"
    return $?
  fi

  [[ "$base" == $pattern ]]
}

ai_detection_confidence() {
  local score="${1:-0}"
  if (( score >= 3 )); then
    printf 'high\n'
  elif (( score >= 2 )); then
    printf 'medium\n'
  elif (( score >= 1 )); then
    printf 'low\n'
  else
    printf 'unknown\n'
  fi
}

ai_detection_ignored_dir() {
  case "${1##*/}" in
    .git|node_modules|.agentic|vendor|dist|build|out|target|coverage|.venv|__pycache__|.next|.nuxt|.output|bower_components)
      return 0
      ;;
  esac
  return 1
}

# Resolve an accepted target through `cd -P` so a symlinked root reports the
# same canonical evidence and display path as the real directory (AEF-011).
ai_detection_canonical_target() {
  local target="$1" canonical
  canonical="$(cd -P "$target" 2>/dev/null && pwd)" || return 1
  [[ -n "$canonical" ]] || return 1
  printf '%s\n' "$canonical"
}

# True when non-ignored directories exist just beyond the configured depth, so
# the report can say the scan was truncated (AEF-021).
ai_detection_scan_truncated() {
  local target_root="$1" max_depth="$2" next_depth found
  next_depth=$((max_depth + 1))
  found="$(find "$target_root" -mindepth "$next_depth" -maxdepth "$next_depth" \
    -type d \( -name .git -o -name node_modules -o -name .agentic -o \
      -name vendor -o -name dist -o -name build -o -name out -o \
      -name target -o -name coverage -o -name .venv -o -name __pycache__ -o \
      -name .next -o -name .nuxt -o -name .output -o -name bower_components \) -prune \
    -o -type d -print -quit 2>/dev/null)"
  [[ -n "$found" ]]
}

# Keep display paths from colliding with the pipe/comma record delimiters.
ai_detection_clean_relative() {
  local path="$1"
  path="${path//|/%7C}"
  path="${path//,/%2C}"
  printf '%s' "$path"
}

ai_detection_files_in_dir() {
  local dir="$1"
  [[ -d "$dir" ]] || return 0
  find "$dir" -maxdepth 1 -type f -print 2>/dev/null | LC_ALL=C sort
}

ai_detection_load_files() {
  local dir="$1" file
  AI_DETECT_FILES=()
  while IFS= read -r file; do
    AI_DETECT_FILES+=("$file")
  done < <(ai_detection_files_in_dir "$dir")
}

ai_detection_append_evidence() {
  local current="${1:-}" addition="${2:-}" item result
  result="$current"
  local -a items=()
  IFS=',' read -ra items <<< "$addition"
  for item in ${items[@]+"${items[@]}"}; do
    [[ -n "$item" ]] || continue
    case ",$result," in
      *",$item,"*) continue ;;
    esac
    if [[ -z "$result" ]]; then
      result="$item"
    else
      result="$result,$item"
    fi
  done
  printf '%s' "$result"
}

# Score the current AI_DETECT_FILES list against one registry signal field.
ai_detection_score_signals() {
  local root="$1" signals="$2" score=0 evidence="" rel file signal pattern weight
  local i j
  local -a signal_list=()
  IFS=',' read -ra signal_list <<< "$signals"

  for ((i = 0; i < ${#signal_list[@]}; i++)); do
    signal="${signal_list[$i]}"
    pattern="$(ai_detection_signal_pattern "$signal")"
    weight="$(ai_detection_signal_weight "$signal")"
    for ((j = 0; j < ${#AI_DETECT_FILES[@]}; j++)); do
      file="${AI_DETECT_FILES[$j]}"
      ai_detection_signal_matches "$signal" "$file" || continue
      rel="$(ai_detection_clean_relative "${file#"$root"/}")"
      case ",$evidence," in
        *",$rel,"*) continue ;;
      esac
      if [[ -z "$evidence" ]]; then
        evidence="$rel"
      else
        evidence="$evidence,$rel"
      fi
      score=$((score + weight))
    done
  done

  AI_DETECT_SCORE="$score"
  AI_DETECT_EVIDENCE="$evidence"
}

# Print scope|id|label|confidence|score|evidence for every rule with evidence.
ai_detection_analyze_dir() {
  local framework_root="$1" target_root="$2" dir="$3" scope="$4"
  local registry line id label signals confidence score evidence

  registry="$(ai_detection_registry_path "$framework_root")"
  [[ -s "$registry" ]] || {
    ai_error "missing detection registry: config/detection.json"
    return 1
  }
  ai_detection_load_files "$dir"

  while IFS= read -r line; do
    id="${line%%|*}"
    label="$(ai_detection_record_field "$line" 2)"
    signals="$(ai_detection_record_field "$line" 3)"
    ai_detection_score_signals "$target_root" "$signals"
    score="$AI_DETECT_SCORE"
    evidence="$AI_DETECT_EVIDENCE"
    ((score > 0)) || continue
    confidence="$(ai_detection_confidence "$score")"
    printf '%s|%s|%s|%s|%s|%s\n' \
      "$scope" "$id" "$label" "$confidence" "$score" "$evidence"
  done < <(ai_detection_entries "$registry")
}

# Print marker|confidence|score|evidence for root-level workspace declarations.
ai_detection_marker_record() {
  local framework_root="$1" target_root="$2"
  local registry line signals confidence score evidence

  registry="$(ai_detection_registry_path "$framework_root")"
  [[ -s "$registry" ]] || {
    ai_error "missing detection registry: config/detection.json"
    return 1
  }
  ai_detection_load_files "$target_root"

  while IFS= read -r line; do
    signals="$(ai_detection_record_field "$line" 3)"
    ai_detection_score_signals "$target_root" "$signals"
    score="$AI_DETECT_SCORE"
    evidence="$AI_DETECT_EVIDENCE"
    ((score > 0)) || continue
    confidence="$(ai_detection_confidence "$score")"
    printf 'marker|%s|%s|%s\n' "$confidence" "$score" "$evidence"
  done < <(ai_detection_markers "$registry")
}

# Candidate workspace directories are shallow, sorted, and pruned before scan.
ai_detection_workspace_dirs() {
  local target_root="$1" max_depth="$2"
  find "$target_root" -mindepth 1 -maxdepth "$max_depth" \
    -type d \( -name .git -o -name node_modules -o -name .agentic -o \
      -name vendor -o -name dist -o -name build -o -name out -o \
      -name target -o -name coverage -o -name .venv -o -name __pycache__ -o \
      -name .next -o -name .nuxt -o -name .output -o -name bower_components \) -prune \
    -o -type d -print 2>/dev/null | LC_ALL=C sort
}

ai_detection_reset_state() {
  AI_DETECT_IDS=()
  AI_DETECT_LABELS=()
  AI_DETECT_SCORES=()
  AI_DETECT_EVIDENCES=()
}

ai_detection_add_stack() {
  local id="$1" label="$2" score="$3" evidence="$4" i
  for ((i = 0; i < ${#AI_DETECT_IDS[@]}; i++)); do
    if [[ "${AI_DETECT_IDS[$i]}" == "$id" ]]; then
      AI_DETECT_SCORES[$i]=$((AI_DETECT_SCORES[$i] + score))
      AI_DETECT_EVIDENCES[$i]="$(ai_detection_append_evidence \
        "${AI_DETECT_EVIDENCES[$i]}" "$evidence")"
      return 0
    fi
  done
  AI_DETECT_IDS+=("$id")
  AI_DETECT_LABELS+=("$label")
  AI_DETECT_SCORES+=("$score")
  AI_DETECT_EVIDENCES+=("$evidence")
}

# Emit deterministic records:
#   summary|layout|confidence|workspaces|stacks|marker_confidence|marker_evidence
#   stack|id|label|confidence|score|evidence
#   workspace|relative_path|confidence|score|stacks|evidence
ai_detection_records() {
  local framework_root="$1" target_root="$2" max_depth="${3:-$AI_DETECT_MAX_DEPTH}"
  local registry marker_line marker_conf="unknown" marker_score=0 marker_evidence=""
  local line id label scope score evidence confidence
  local dir ws_total ws_max ws_stacks ws_evidence ws_conf nested root_max=0
  local layout layout_conf truncated=0
  local i j
  local -a candidates=() kept_dirs=() workspace_records=()

  [[ "$max_depth" =~ ^[0-9]+$ ]] || max_depth="4"
  ((max_depth > 0)) || max_depth="4"
  ai_validate_target "$target_root" || return 1
  target_root="$(ai_detection_canonical_target "$target_root")" || return 1
  registry="$(ai_detection_registry_path "$framework_root")"
  [[ -s "$registry" ]] || {
    ai_error "missing detection registry: config/detection.json"
    return 1
  }

  ai_detection_reset_state
  marker_line="$(ai_detection_marker_record "$framework_root" "$target_root")"
  if [[ -n "$marker_line" ]]; then
    IFS='|' read -r _ marker_conf marker_score marker_evidence <<< "$marker_line"
  fi

  while IFS='|' read -r scope id label confidence score evidence; do
    ai_detection_add_stack "$id" "$label" "$score" "$evidence"
    ((score > root_max)) && root_max="$score"
  done < <(ai_detection_analyze_dir "$framework_root" "$target_root" "$target_root" root)

  while IFS= read -r dir; do
    candidates+=("$dir")
  done < <(ai_detection_workspace_dirs "$target_root" "$max_depth")

  for ((i = 0; i < ${#candidates[@]}; i++)); do
    dir="${candidates[$i]}"
    nested=0
    for ((j = 0; j < ${#kept_dirs[@]}; j++)); do
      if [[ "$dir" == "${kept_dirs[$j]}/"* ]]; then
        nested=1
        break
      fi
    done
    ((nested == 1)) && continue

    ws_max=0
    ws_stacks=""
    ws_evidence=""
    while IFS='|' read -r scope id label confidence score evidence; do
      ai_detection_add_stack "$id" "$label" "$score" "$evidence"
      ((score > ws_max)) && ws_max="$score"
      ws_stacks="$(ai_detection_append_evidence "$ws_stacks" "$id")"
      ws_evidence="$(ai_detection_append_evidence "$ws_evidence" "$evidence")"
    done < <(ai_detection_analyze_dir "$framework_root" "$target_root" "$dir" workspace)
    ((ws_max > 0)) || continue

    kept_dirs+=("$dir")
    # Workspace confidence is the strongest rule in that directory, not a sum
    # that makes weak co-located evidence look high confidence (AEF-020).
    ws_conf="$(ai_detection_confidence "$ws_max")"
    workspace_records+=("workspace|$(ai_detection_clean_relative "${dir#"$target_root"/}")|$ws_conf|$ws_max|${ws_stacks%,}|${ws_evidence%,}")
  done

  if [[ "$marker_conf" == "high" || "$marker_conf" == "medium" ]]; then
    layout="monorepo"
    layout_conf="$marker_conf"
  elif (( ${#kept_dirs[@]} > 0 )); then
    layout="monorepo"
    layout_conf="medium"
  else
    layout="single"
    layout_conf="$(ai_detection_confidence "$root_max")"
  fi

  printf 'summary|%s|%s|%s|%s|%s|%s\n' \
    "$layout" "$layout_conf" "${#kept_dirs[@]}" "${#AI_DETECT_IDS[@]}" \
    "$marker_conf" "${marker_evidence:-none}"
  ai_detection_scan_truncated "$target_root" "$max_depth" && truncated=1
  printf 'scan|%s|%s\n' "$max_depth" "$truncated"
  for ((i = 0; i < ${#AI_DETECT_IDS[@]}; i++)); do
    confidence="$(ai_detection_confidence "${AI_DETECT_SCORES[$i]}")"
    printf 'stack|%s|%s|%s|%s|%s\n' \
      "${AI_DETECT_IDS[$i]}" "${AI_DETECT_LABELS[$i]}" "$confidence" \
      "${AI_DETECT_SCORES[$i]}" "${AI_DETECT_EVIDENCES[$i]}"
  done
  for ((i = 0; i < ${#workspace_records[@]}; i++)); do
    printf '%s\n' "${workspace_records[$i]}"
  done
}

ai_detection_report() {
  local framework_root="$1" target_root="$2"
  local records kind a b c d e f canonical

  canonical="$(ai_detection_canonical_target "$target_root")" || {
    ai_error "target path is not accessible: $target_root"
    return 1
  }
  target_root="$canonical"
  records="$(ai_detection_records "$framework_root" "$target_root")" || return 1
  printf '[agentic-init] Project detection for %s\n' "$target_root"
  while IFS='|' read -r kind a b c d e f; do
    case "$kind" in
      summary)
        printf '[agentic-init] Layout: %s (confidence: %s, workspaces: %s, stacks: %s)\n' \
          "$a" "$b" "$c" "$d"
        if [[ "$e" != "unknown" && "$e" != "none" ]]; then
          printf '[agentic-init] Workspace marker: %s confidence (%s)\n' "$e" "$f"
        fi
        if [[ "$d" == "0" ]]; then
          printf '[agentic-init] No stack evidence found; facts remain TBD.\n'
        fi
        ;;
      scan)
        if [[ "$b" == "1" ]]; then
          printf '[agentic-init] Workspace scan depth: %s (truncated; use --detect-depth N to widen)\n' "$a"
        else
          printf '[agentic-init] Workspace scan depth: %s\n' "$a"
        fi
        ;;
      stack)
        printf '[agentic-init] Stack: %s - %s - %s confidence (score %s)\n' \
          "$a" "$b" "$c" "$d"
        printf '[agentic-init]   evidence: %s\n' "$e"
        ;;
      workspace)
        printf '[agentic-init] Workspace: %s - %s confidence (score %s, stacks: %s)\n' \
          "$a" "$b" "$c" "$d"
        printf '[agentic-init]   evidence: %s\n' "$e"
        ;;
    esac
  done <<< "$records"
  printf '[agentic-init] Detection is read-only evidence; no stack is selected and nothing was written.\n'
}
