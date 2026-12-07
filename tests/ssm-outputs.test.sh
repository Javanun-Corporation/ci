#!/usr/bin/env bash
# Tests for scripts/ssm-outputs.sh with a stub aws on PATH. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/ssm-outputs.sh"
# shellcheck source=tests/lib-stubs.sh
. "$here/lib-stubs.sh"
make_stubs
work="$(mktemp -d)"
trap 'rm -rf "${STUB_DIR:?}" "${work:?}"' EXIT

secret_value="https://secret-host.example/stage"

# writes_env_lines
clear_stub_state
rm -f "${work:?}/.env"
cat > "$STUB_DIR/resp/ssm_get-parameters" <<JSON
{"Parameters":[{"Name":"/beesure/dev/outputs/ApiUrl","Value":"$secret_value"},{"Name":"/beesure/dev/outputs/PoolId","Value":"pool-1"}],"InvalidParameters":[]}
JSON
status=0
out="$(ENVIRONMENT=dev NAMES=$'API_URL=ApiUrl\nPOOL=PoolId' FILE="$work/.env" PATH="$STUB_DIR/bin:$PATH" bash "$script" 2>&1)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
grep -qx "API_URL=$secret_value" "$work/.env" || problems="$problems no-api-line"
grep -qx "POOL=pool-1" "$work/.env" || problems="$problems no-pool-line"
grep -q -- "--names /beesure/dev/outputs/ApiUrl /beesure/dev/outputs/PoolId" "$STUB_DIR/aws.log" || problems="$problems wrong-names"
[ "$(wc -l < "$STUB_DIR/aws.log")" -eq 1 ] || problems="$problems more-than-one-call"
record writes_env_lines "$problems"

# value_not_printed (checks the output of the previous run)
problems=""
case "$out" in *"$secret_value"*) problems=" value-in-output" ;; esac
case "$out" in *pool-1*) problems="$problems value-in-output" ;; esac
record value_not_printed "$problems"

# missing_parameter_fails_with_name
clear_stub_state
rm -f "${work:?}/.env"
cat > "$STUB_DIR/resp/ssm_get-parameters" <<'JSON'
{"Parameters":[{"Name":"/beesure/dev/outputs/ApiUrl","Value":"x"}],"InvalidParameters":["/beesure/dev/outputs/PoolId"]}
JSON
status=0
out="$(ENVIRONMENT=dev NAMES=$'API_URL=ApiUrl\nPOOL=PoolId' FILE="$work/.env" PATH="$STUB_DIR/bin:$PATH" bash "$script" 2>&1)" || status=$?
problems=""
[ "$status" -eq 1 ] || problems="$problems exit=$status"
printf '%s\n' "$out" | grep -q "/beesure/dev/outputs/PoolId" || problems="$problems name-not-reported"
[ ! -s "$work/.env" ] || problems="$problems file-written"
record missing_parameter_fails_with_name "$problems"

finish
