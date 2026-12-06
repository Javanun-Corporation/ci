#!/usr/bin/env bash
# Tests for scripts/amplify-deploy.sh with stub aws, curl, zip and sleep on PATH. Exits non-zero if any case fails.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/amplify-deploy.sh"
# shellcheck source=tests/lib-stubs.sh
. "$here/lib-stubs.sh"
make_stubs
site="$(mktemp -d)"
trap 'rm -rf "${STUB_DIR:?}" "${site:?}"' EXIT
echo "<html></html>" > "$site/index.html"

# deploy [timeout seconds]: runs the script against the stubs (sleep is stubbed, so the poll costs nothing); prints its output.
deploy() {
  APP_ID=app123 BRANCH=dev DIR="$site" REGION=us-east-1 POLL_SECONDS=1 TIMEOUT_SECONDS="${1:-30}" \
    GITHUB_OUTPUT="$STUB_DIR/github_output" PATH="$STUB_DIR/bin:$PATH" bash "$script" 2>&1
}

# reset <list-jobs json> <get-job status...>: clears the previous case and sets the canned responses.
reset() {
  clear_stub_state
  echo "$1" > "$STUB_DIR/resp/amplify_list-jobs"
  shift
  echo '{"jobId":"7","zipUploadUrl":"https://upload.example/zip"}' > "$STUB_DIR/resp/amplify_create-deployment"
  : > "$STUB_DIR/resp/amplify_get-job.seq"
  local state
  for state in "$@"; do
    echo "{\"job\":{\"summary\":{\"status\":\"$state\"}}}" >> "$STUB_DIR/resp/amplify_get-job.seq"
  done
}

# succeed_exits_0
reset '{"jobSummaries":[{"jobId":"6","status":"SUCCEED"}]}' RUNNING SUCCEED
status=0
out="$(deploy)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
grep -qx "url=https://dev.app123.amplifyapp.com" "$STUB_DIR/github_output" || problems="$problems no-url-output"
grep -q "amplify start-deployment --app-id app123 --branch-name dev --job-id 7" "$STUB_DIR/aws.log" || problems="$problems no-start"
grep -q -- "--upload-file .* https://upload.example/zip" "$STUB_DIR/curl.log" || problems="$problems no-upload"
if grep -q "amplify stop-job" "$STUB_DIR/aws.log"; then problems="$problems stopped-a-finished-job"; fi
record succeed_exits_0 "$problems"

# failed_exits_1
reset '{"jobSummaries":[]}' FAILED
status=0
out="$(deploy)" || status=$?
problems=""
[ "$status" -eq 1 ] || problems="$problems exit=$status"
printf '%s\n' "$out" | grep -q "FAILED" || problems="$problems no-failed-message"
[ ! -s "$STUB_DIR/github_output" ] || problems="$problems url-written"
record failed_exits_1 "$problems"

# stops_running_job_first
reset '{"jobSummaries":[{"jobId":"5","status":"RUNNING"},{"jobId":"4","status":"PENDING"},{"jobId":"3","status":"SUCCEED"}]}' SUCCEED
status=0
out="$(deploy)" || status=$?
problems=""
[ "$status" -eq 0 ] || problems="$problems exit=$status"
grep -q "stop-job .*--job-id 5" "$STUB_DIR/aws.log" || problems="$problems job5-not-stopped"
grep -q "stop-job .*--job-id 4" "$STUB_DIR/aws.log" || problems="$problems job4-not-stopped"
if grep -q "stop-job .*--job-id 3" "$STUB_DIR/aws.log"; then problems="$problems job3-stopped"; fi
stop_line="$(grep -n "stop-job" "$STUB_DIR/aws.log" | head -1 | cut -d: -f1)"
create_line="$(grep -n "create-deployment" "$STUB_DIR/aws.log" | head -1 | cut -d: -f1)"
if [ -z "$stop_line" ] || [ -z "$create_line" ] || [ "$stop_line" -ge "$create_line" ]; then problems="$problems wrong-order"; fi
record stops_running_job_first "$problems"

# times_out
reset '{"jobSummaries":[]}' RUNNING
status=0
out="$(deploy 3)" || status=$?
problems=""
[ "$status" -eq 1 ] || problems="$problems exit=$status"
printf '%s\n' "$out" | grep -q "still RUNNING" || problems="$problems no-timeout-message"
record times_out "$problems"

finish
