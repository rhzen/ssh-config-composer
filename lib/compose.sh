#!/usr/bin/env bash
# Composition helpers for ssh-config-build.

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

toml_parse() {
  local file="$1"
  local section=""
  local line key value
  CONFIG_OUTPUT=""
  CONFIG_HEADER=""
  FRAGMENT_NAMES=()
  FRAGMENT_FILES=()
  FRAGMENT_ENABLED=()

  if [[ ! -f "$file" ]]; then
    printf 'missing manifest: %s\n' "$file" >&2
    return 1
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(trim "$line")"
    [[ -z "$line" ]] && continue

    if [[ "$line" == "[output]" ]]; then
      section="output"
      continue
    fi
    if [[ "$line" == "[[fragment]]" ]]; then
      section="fragment"
      FRAGMENT_NAMES+=("")
      FRAGMENT_FILES+=("")
      FRAGMENT_ENABLED+=("true")
      continue
    fi
    if [[ "$line" =~ ^\[(.+)\]$ ]]; then
      section="other"
      continue
    fi

    if [[ "$line" =~ ^([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*["](.*)["]$ ]]; then
      key="${BASH_REMATCH[1]}"
      value="${BASH_REMATCH[2]}"
    elif [[ "$line" =~ ^([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*(true|false)$ ]]; then
      key="${BASH_REMATCH[1]}"
      value="${BASH_REMATCH[2]}"
    else
      printf 'invalid manifest line: %s\n' "$line" >&2
      return 1
    fi

    case "$section" in
      output)
        case "$key" in
          path) CONFIG_OUTPUT="$value" ;;
          header) CONFIG_HEADER="$value" ;;
        esac
        ;;
      fragment)
        local idx=$(( ${#FRAGMENT_NAMES[@]} - 1 ))
        case "$key" in
          name) FRAGMENT_NAMES[$idx]="$value" ;;
          file) FRAGMENT_FILES[$idx]="$value" ;;
          enabled) FRAGMENT_ENABLED[$idx]="$value" ;;
        esac
        ;;
    esac
  done < "$file"

  return 0
}

compose_config() {
  local fragment_dir="$1"
  local header="${2:-}"
  local idx name file enabled path first=1

  if [[ -n "$header" ]]; then
    printf '%s\n' "$header"
  fi

  for idx in "${!FRAGMENT_FILES[@]}"; do
    name="${FRAGMENT_NAMES[$idx]}"
    file="${FRAGMENT_FILES[$idx]}"
    enabled="${FRAGMENT_ENABLED[$idx]}"
    [[ "$enabled" == "false" ]] && continue
    if [[ -z "$file" ]]; then
      printf 'fragment %s has no file\n' "${name:-$idx}" >&2
      return 1
    fi
    path="$fragment_dir/$file"
    if [[ ! -f "$path" ]]; then
      printf 'missing fragment: %s\n' "$path" >&2
      return 1
    fi
    if [[ $first -eq 0 ]]; then
      printf '\n'
    fi
    first=0
    cat "$path"
    if [[ -n "$(tail -c 1 "$path")" ]]; then
      printf '\n'
    fi
  done
  return 0
}
