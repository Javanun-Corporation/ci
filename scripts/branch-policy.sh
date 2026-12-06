#!/usr/bin/env bash
# Checks that a pull request's source branch may merge into its base branch.
# Reads BASE, HEAD, INTEGRATION, PREFIXES (space-separated) and CHAIN (space-separated, in promotion order).
# Exit 0 = allowed, exit 1 = refused with a ::error:: line.
set -euo pipefail

if [ "$BASE" = "$INTEGRATION" ]; then
  for prefix in $PREFIXES; do
    case "$HEAD" in
      # ?* needs at least one character after the slash, so "feature/" alone is refused.
      "$prefix"/?*) echo "$HEAD may merge into $BASE"; exit 0 ;;
    esac
  done
  echo "::error::Pull requests into $BASE must come from a branch named <prefix>/..., with a prefix from: $PREFIXES. This one comes from $HEAD."
  exit 1
fi

previous=""
for branch in $CHAIN; do
  if [ "$branch" = "$BASE" ]; then
    if [ "$HEAD" = "$previous" ]; then
      echo "$HEAD may merge into $BASE"
      exit 0
    fi
    echo "::error::Pull requests into $BASE must come from $previous. This one comes from $HEAD."
    exit 1
  fi
  previous="$branch"
done

echo "$BASE is not a protected branch"
