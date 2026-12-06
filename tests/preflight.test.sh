#!/usr/bin/env bash
# Tests for scripts/preflight.sh. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/preflight.sh"
# shellcheck source=tests/lib-stubs.sh
. "$here/lib-stubs.sh"

# run <name> <expected exit> [text the output must contain...]: VARS_JSON, REQUIRED_VARS and SECRET_FLAGS come from the environment.
run() {
  local name="$1" expected="$2" out status=0 problems="" want
  shift 2
  out="$(bash "$script" 2>&1)" || status=$?
  [ "$status" -eq "$expected" ] || problems="$problems exit=$status"
  for want in "$@"; do
    printf '%s\n' "$out" | grep -q -- "$want" || problems="$problems missing-output($want)"
  done
  record "$name" "$problems"
}

VARS_JSON='{"A":"1","B":"2","EMPTY":""}' REQUIRED_VARS=$'A\nB' SECRET_FLAGS='KEY=true' \
  run all_present_passes 0 "All required"
VARS_JSON='{"A":"1"}' REQUIRED_VARS=$'A\nB' SECRET_FLAGS='' \
  run missing_var_named 1 "Missing variable B"
VARS_JSON='{"A":"1"}' REQUIRED_VARS='A' SECRET_FLAGS='KEY=false' \
  run missing_secret_named 1 "Missing secret KEY"
VARS_JSON='{"A":"1","EMPTY":""}' REQUIRED_VARS=$'EMPTY\nB\nA' SECRET_FLAGS=$'K1=false\nK2=true\nK3=false' \
  run lists_every_missing_name 1 "Missing variable EMPTY" "Missing variable B" "Missing secret K1" "Missing secret K3"

finish
