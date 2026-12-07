#!/usr/bin/env bash
# Deploys a folder to an Amplify app branch with create-deployment, upload and start-deployment, then waits for the job.
# Reads APP_ID, BRANCH, DIR, REGION. POLL_SECONDS (default 10) and TIMEOUT_SECONDS (default 900) tune the wait.
# Exit 0 = job SUCCEED, exit 1 = FAILED, CANCELLED or timed out. Writes url=<site url> to $GITHUB_OUTPUT (stdout when unset).
set -euo pipefail

app_id="${APP_ID:?APP_ID is required}"
branch="${BRANCH:?BRANCH is required}"
dir="${DIR:?DIR is required}"
region="${REGION:?REGION is required}"
poll="${POLL_SECONDS:-10}"
timeout="${TIMEOUT_SECONDS:-900}"
out="${GITHUB_OUTPUT:-/dev/stdout}"

if [ ! -d "$dir" ]; then
  echo "::error::Folder $dir does not exist"
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
zipfile="$work/deploy.zip"

# A stuck PENDING or RUNNING job blocks create-deployment, so stop it first.
jobs_json="$(aws amplify list-jobs --app-id "$app_id" --branch-name "$branch" --max-results 10 --region "$region" --output json)"
stuck="$(printf '%s' "$jobs_json" | jq -r '.jobSummaries[]? | select(.status == "PENDING" or .status == "RUNNING") | .jobId')"
while IFS= read -r job_id; do
  [ -n "$job_id" ] || continue
  echo "Stopping job $job_id"
  aws amplify stop-job --app-id "$app_id" --branch-name "$branch" --job-id "$job_id" --region "$region" >/dev/null
done <<< "$stuck"

# index.html must sit at the archive root, so zip the folder's contents.
if command -v zip >/dev/null 2>&1; then
  (cd "$dir" && zip -qr "$zipfile" .)
else
  (cd "$dir" && python3 -m zipfile -c "$zipfile" ./*)
fi

created="$(aws amplify create-deployment --app-id "$app_id" --branch-name "$branch" --region "$region" --output json)"
job_id="$(printf '%s' "$created" | jq -r '.jobId')"
upload_url="$(printf '%s' "$created" | jq -r '.zipUploadUrl')"
curl -sS -f -X PUT -H "Content-Type: application/zip" --upload-file "$zipfile" "$upload_url"
aws amplify start-deployment --app-id "$app_id" --branch-name "$branch" --job-id "$job_id" --region "$region" >/dev/null
echo "Started job $job_id"

url="https://$branch.$app_id.amplifyapp.com"
elapsed=0
while true; do
  status="$(aws amplify get-job --app-id "$app_id" --branch-name "$branch" --job-id "$job_id" --region "$region" --output json | jq -r '.job.summary.status')"
  case "$status" in
    SUCCEED)
      echo "url=$url" >> "$out"
      echo "Deployed to $url"
      exit 0
      ;;
    FAILED | CANCELLED)
      echo "::error::Amplify job $job_id ended as $status"
      exit 1
      ;;
  esac
  if [ "$elapsed" -ge "$timeout" ]; then
    echo "::error::Amplify job $job_id was still $status after ${timeout}s"
    exit 1
  fi
  sleep "$poll"
  elapsed=$((elapsed + poll))
done
