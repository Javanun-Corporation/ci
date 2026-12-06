#!/usr/bin/env bash
# Decides whether the AI review runs for a pull request.
# Reads AGENT, HAS_ANTHROPIC_KEY, HAS_OPENAI_KEY (true/false), IS_DRAFT, HEAD_REPO, BASE_REPO, BASE_REF, HEAD_REF and CHAIN.
# Writes run=true|false, agent=claude|codex| and reason=<text> to $GITHUB_OUTPUT (stdout when unset). Always exits 0.
set -u

out="${GITHUB_OUTPUT:-/dev/stdout}"

emit() {
  { echo "run=$1"; echo "agent=$2"; echo "reason=$3"; } >> "$out"
}

skip() {
  local reason="$1"
  if [ "$reason" != "agent off" ]; then
    echo "::warning::AI review skipped: $reason"
  fi
  emit false "" "$reason"
  exit 0
}

agent="$(printf '%s' "${AGENT:-}" | tr '[:upper:]' '[:lower:]')"

case "$agent" in
  "" | off) skip "agent off" ;;
  claude | codex) ;;
  *) skip "AI_REVIEW_AGENT is '$AGENT', which is not claude, codex or off" ;;
esac

[ "${IS_DRAFT:-false}" != "true" ] || skip "the pull request is a draft"
[ "${HEAD_REPO:-}" = "${BASE_REPO:-}" ] || skip "the pull request comes from a fork"

# A promotion is HEAD_REF being the branch right before BASE_REF in CHAIN.
previous=""
for branch in ${CHAIN:-}; do
  if [ "$branch" = "${BASE_REF:-}" ] && [ -n "$previous" ] && [ "$previous" = "${HEAD_REF:-}" ]; then
    skip "the pull request is a promotion from $previous to $branch"
  fi
  previous="$branch"
done

# Keys are checked last: a fork PR has no secrets, and it should skip for being a fork.
case "$agent" in
  claude) [ "${HAS_ANTHROPIC_KEY:-false}" = "true" ] || skip "AI_REVIEW_AGENT is claude but ANTHROPIC_API_KEY is not available" ;;
  codex) [ "${HAS_OPENAI_KEY:-false}" = "true" ] || skip "AI_REVIEW_AGENT is codex but OPENAI_API_KEY is not available" ;;
esac

emit true "$agent" "review runs"
