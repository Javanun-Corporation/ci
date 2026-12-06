#!/usr/bin/env bash
# Tests for scripts/version-check.sh with stub curl and sleep on PATH. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/version-check.sh"
# shellcheck source=tests/lib-stubs.sh
. "$here/lib-stubs.sh"
make_stubs
trap 'rm -rf "${STUB_DIR:?}"' EXIT

# check <expected> [NAME=value...]: runs the script against the stub with 3 attempts.
check() {
  local expected="$1"
  shift
  rm -f "${STUB_DIR:?}/curl.log" "${STUB_DIR:?}/count_curl" "${STUB_DIR:?}/sleep.log"
  env URL=https://app.example/version EXPECTED="$expected" ATTEMPTS=3 DELAY=1 "$@" PATH="$STUB_DIR/bin:$PATH" bash "$script" 2>&1
}

# match_passes
echo '{"commit":"abc123"}' > "$STUB_DIR/resp/curl.seq"
status=0
out="$(check abc123)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
[ "$(wc -l < "$STUB_DIR/curl.log")" -eq 1 ] || problems="$problems more-than-one-fetch"
record match_passes "$problems"

# mismatch_fails_with_value
echo '{"commit":"old999"}' > "$STUB_DIR/resp/curl.seq"
status=0
out="$(check abc123)" || status=$?
problems=""
[ "$status" -eq 1 ] || problems="$problems exit=$status"
printf '%s\n' "$out" | grep -q "::error::.*old999" || problems="$problems value-not-reported"
[ "$(wc -l < "$STUB_DIR/curl.log")" -eq 3 ] || problems="$problems wrong-attempt-count"
record mismatch_fails_with_value "$problems"

# retries_until_match
printf '%s\n' '{"commit":"old999"}' '{"commit":"old999"}' '{"commit":"abc123"}' > "$STUB_DIR/resp/curl.seq"
status=0
out="$(check abc123)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
[ "$(wc -l < "$STUB_DIR/curl.log")" -eq 3 ] || problems="$problems wrong-attempt-count"
record retries_until_match "$problems"

# custom_field_passes
echo '{"version":"1.2.3","commit":"zzz"}' > "$STUB_DIR/resp/curl.seq"
status=0
out="$(check 1.2.3 FIELD=version)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
record custom_field_passes "$problems"

finish
