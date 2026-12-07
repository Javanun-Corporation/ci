#!/usr/bin/env bash
# Reads /beesure/<environment>/outputs/<OutputName> parameters and appends ENV_KEY=value lines to a file.
# Reads ENVIRONMENT, NAMES (lines ENV_KEY=OutputName) and FILE (default .env). Values are never printed.
# Exit 1 when a parameter does not exist, naming it.
set -euo pipefail

environment="${ENVIRONMENT:?ENVIRONMENT is required}"
file="${FILE:-.env}"
prefix="/beesure/$environment/outputs"

keys=()
outputs=()
while IFS= read -r line; do
  line="${line//[[:space:]]/}"
  [ -n "$line" ] || continue
  case "$line" in
    ?*=?*) ;;
    *) echo "::error::Bad names line '$line', expected ENV_KEY=OutputName"; exit 1 ;;
  esac
  keys+=("${line%%=*}")
  outputs+=("${line#*=}")
done <<< "${NAMES:-}"

if [ "${#keys[@]}" -eq 0 ]; then
  echo "No names given, nothing to read"
  exit 0
fi

# get-parameters takes at most 10 names per call.
lines=""
missing=""
i=0
while [ "$i" -lt "${#keys[@]}" ]; do
  names=()
  for ((j = i; j < i + 10 && j < ${#keys[@]}; j++)); do
    names+=("$prefix/${outputs[$j]}")
  done
  response="$(aws ssm get-parameters --names "${names[@]}" --output json)"
  invalid="$(printf '%s' "$response" | jq -r '.InvalidParameters[]?')"
  if [ -n "$invalid" ]; then
    missing="$missing$invalid"$'\n'
  fi
  for ((j = i; j < i + 10 && j < ${#keys[@]}; j++)); do
    value="$(printf '%s' "$response" | jq -r --arg o "${outputs[$j]}" '.Parameters[]? | select(.Name | endswith("/" + $o)) | .Value')"
    lines="$lines${keys[$j]}=$value"$'\n'
  done
  i=$((i + 10))
done

if [ -n "$missing" ]; then
  while IFS= read -r name; do
    [ -n "$name" ] && echo "::error::SSM parameter $name does not exist"
  done <<< "$missing"
  exit 1
fi

printf '%s' "$lines" >> "$file"
echo "Wrote ${#keys[@]} value(s) to $file"
