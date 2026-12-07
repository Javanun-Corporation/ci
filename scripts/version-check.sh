#!/usr/bin/env bash
# Fetches a URL and passes when the JSON it returns has FIELD equal to EXPECTED.
# Reads URL, EXPECTED, FIELD (default commit), ATTEMPTS (default 10) and DELAY seconds between attempts (default 15).
# Exit 0 = match, exit 1 = no match after the last attempt, printing the value it got.
set -euo pipefail

url="${URL:?URL is required}"
expected="${EXPECTED:?EXPECTED is required}"
field="${FIELD:-commit}"
attempts="${ATTEMPTS:-10}"
delay="${DELAY:-15}"

got=""
n=1
while [ "$n" -le "$attempts" ]; do
  body="$(curl -sS -f -L "$url" 2>/dev/null || true)"
  got="$(printf '%s' "$body" | jq -r --arg f "$field" '.[$f] // empty' 2>/dev/null || true)"
  if [ "$got" = "$expected" ]; then
    echo "$url reports $field $expected"
    exit 0
  fi
  echo "Attempt $n of $attempts: $field is '${got:-<none>}', expected '$expected'"
  if [ "$n" -lt "$attempts" ]; then
    sleep "$delay"
  fi
  n=$((n + 1))
done

echo "::error::$url reports $field '${got:-<none>}', expected '$expected'"
exit 1
