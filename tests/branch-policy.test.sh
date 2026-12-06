#!/usr/bin/env bash
# Tests for scripts/branch-policy.sh. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/branch-policy.sh"
fails=0
total=0

# check <name> <expected-exit> <base> <head>, with INTEGRATION, PREFIXES and CHAIN taken from the environment (defaults below).
check() {
  local name="$1" expected="$2" base="$3" head="$4" actual
  total=$((total + 1))
  BASE="$base" HEAD="$head" \
    INTEGRATION="${INTEGRATION:-dev}" \
    PREFIXES="${PREFIXES:-feature bugfix}" \
    CHAIN="${CHAIN:-dev test live}" \
    bash "$script" >/dev/null 2>&1
  actual=$?
  if [ "$actual" -eq "$expected" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name (expected exit $expected, got $actual)"
    fails=$((fails + 1))
  fi
}

check feature_into_dev_passes 0 dev feature/ci-gates
check bugfix_into_dev_passes 0 dev bugfix/x
check nested_feature_passes 0 dev feature/a/b
check bare_prefix_refused 1 dev feature/
check lookalike_prefix_refused 1 dev featurex/a
check dash_refused 1 dev feature-a
check capital_refused 1 dev Feature/a
check dev_into_dev_refused 1 dev dev
check dev_into_test_passes 0 test dev
check feature_into_test_refused 1 test feature/a
check test_into_live_passes 0 live test
check dev_into_live_refused 1 live dev
check unprotected_base_passes 0 feature/a feature/b
INTEGRATION=main CHAIN=main check main_chain_feature_passes 0 main feature/a
INTEGRATION=main CHAIN=main check main_chain_other_refused 1 main mobile-app

echo "$((total - fails)) of $total passed"
[ "$fails" -eq 0 ]
