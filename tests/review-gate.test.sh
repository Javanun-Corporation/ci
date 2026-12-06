#!/usr/bin/env bash
# Tests for scripts/review-gate.sh. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/review-gate.sh"
fails=0
total=0

# gate: runs the script with the happy-path defaults, overridden by the variables passed as arguments (NAME=value ...).
# GITHUB_OUTPUT is unset so the script writes to stdout.
gate() {
  env -u GITHUB_OUTPUT \
    AGENT=claude HAS_ANTHROPIC_KEY=true HAS_OPENAI_KEY=true IS_DRAFT=false \
    HEAD_REPO=org/app BASE_REPO=org/app BASE_REF=dev HEAD_REF=feature/a CHAIN="dev test live" \
    "$@" bash "$script" 2>&1
}

# expect <name> <expected run> <expected agent> <expect warning: yes|no> NAME=value ...
expect() {
  local name="$1" run="$2" agent="$3" warn="$4" out status=0
  shift 4
  total=$((total + 1))
  out="$(gate "$@")" || status=$?
  local problems=""
  [ "$status" -eq 0 ] || problems="$problems exit=$status"
  printf '%s\n' "$out" | grep -qx "run=$run" || problems="$problems run!=$run"
  printf '%s\n' "$out" | grep -qx "agent=$agent" || problems="$problems agent!=$agent"
  if [ "$warn" = yes ]; then
    printf '%s\n' "$out" | grep -q '^::warning::' || problems="$problems no-warning"
  else
    if printf '%s\n' "$out" | grep -q '^::warning::'; then problems="$problems unexpected-warning"; fi
  fi
  if [ -z "$problems" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name:$problems"
    printf '%s\n' "$out" | sed 's/^/       /'
    fails=$((fails + 1))
  fi
}

expect claude_runs true claude no AGENT=claude
expect codex_runs true codex no AGENT=codex
expect unset_agent_skips false "" no AGENT=
expect off_skips false "" no AGENT=off
expect unknown_agent_skips false "" yes AGENT=gemini
expect missing_key_skips false "" yes AGENT=claude HAS_ANTHROPIC_KEY=false
expect missing_openai_key_skips false "" yes AGENT=codex HAS_OPENAI_KEY=false
expect draft_skips false "" yes IS_DRAFT=true
expect fork_pr_skips false "" yes HEAD_REPO=someone/navigator-app BASE_REPO=Javanun-Corporation/navigator-app
expect promotion_dev_into_test_skips false "" yes BASE_REF=test HEAD_REF=dev
expect promotion_test_into_live_skips false "" yes BASE_REF=live HEAD_REF=test
expect feature_into_test_still_reviewed true claude no BASE_REF=test HEAD_REF=feature/a
expect upper_case_agent_normalised true claude no AGENT=Claude

echo "$((total - fails)) of $total passed"
[ "$fails" -eq 0 ]
