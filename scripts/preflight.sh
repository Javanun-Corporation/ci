#!/usr/bin/env bash
# Fails when a named variable or secret is empty, naming every missing one.
# Reads VARS_JSON (the caller's toJSON(vars)), REQUIRED_VARS (names, one per line) and SECRET_FLAGS (lines NAME=true|false).
# Exit 0 = everything present, exit 1 = at least one missing, with one ::error:: line each.
set -euo pipefail

missing=0
vars_json="${VARS_JSON:-}"
[ -n "$vars_json" ] || vars_json='{}'

while IFS= read -r name; do
  name="${name//[[:space:]]/}"
  [ -n "$name" ] || continue
  value="$(printf '%s' "$vars_json" | jq -r --arg n "$name" '.[$n] // ""')"
  if [ -z "$value" ]; then
    echo "::error::Missing variable $name"
    missing=$((missing + 1))
  fi
done <<< "${REQUIRED_VARS:-}"

while IFS= read -r line; do
  line="${line//[[:space:]]/}"
  [ -n "$line" ] || continue
  name="${line%%=*}"
  flag="${line#*=}"
  if [ "$flag" != "true" ]; then
    echo "::error::Missing secret $name"
    missing=$((missing + 1))
  fi
done <<< "${SECRET_FLAGS:-}"

if [ "$missing" -gt 0 ]; then
  echo "::error::$missing required variable(s) or secret(s) missing; nothing was built"
  exit 1
fi
echo "All required variables and secrets are present"
