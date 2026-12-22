#!/usr/bin/env bash
# Purpose: Dispatch one workflow in another repository and wait for the exact
# run identified by REQUEST_ID. This keeps create/destroy stages sequential.
set -euo pipefail

workflow="${1:?workflow filename is required}"
timeout_seconds="${2:-7200}"

: "${GH_APP_TOKEN:?GH_APP_TOKEN is required}"
: "${TARGET_REPOSITORY:?TARGET_REPOSITORY is required}"
: "${TARGET_REF:?TARGET_REF is required}"
: "${TARGET_ENVIRONMENT:?TARGET_ENVIRONMENT is required}"
: "${REQUEST_ID:?REQUEST_ID is required}"

api="https://api.github.com/repos/$TARGET_REPOSITORY"
headers=(
  -H "Authorization: Bearer $GH_APP_TOKEN"
  -H "Accept: application/vnd.github+json"
  -H "X-GitHub-Api-Version: 2022-11-28"
)

payload="$(jq -cn \
  --arg ref "$TARGET_REF" \
  --arg environment "$TARGET_ENVIRONMENT" \
  --arg request_id "$REQUEST_ID" \
  '{ref:$ref, inputs:{environment:$environment, request_id:$request_id}}')"

echo "Dispatching $TARGET_REPOSITORY/$workflow with request $REQUEST_ID"
curl --fail --silent --show-error \
  -X POST \
  "${headers[@]}" \
  "$api/actions/workflows/$workflow/dispatches" \
  --data "$payload"

deadline=$((SECONDS + timeout_seconds))
run_id=""
run_url=""

while (( SECONDS < deadline )); do
  runs="$(curl --fail --silent --show-error \
    "${headers[@]}" \
    "$api/actions/workflows/$workflow/runs?event=workflow_dispatch&branch=$TARGET_REF&per_page=30")"

  run_id="$(jq -r --arg marker "[$REQUEST_ID]" \
    '.workflow_runs[] | select(.display_title | contains($marker)) | .id' \
    <<<"$runs" | head -n 1)"

  if [[ -n "$run_id" ]]; then
    run_url="$(jq -r --argjson id "$run_id" \
      '.workflow_runs[] | select(.id == $id) | .html_url' <<<"$runs")"
    echo "Discovered target run: $run_url"
    break
  fi

  sleep 10
done

[[ -n "$run_id" ]] || {
  echo "Timed out waiting for target workflow run registration" >&2
  exit 1
}

while (( SECONDS < deadline )); do
  run="$(curl --fail --silent --show-error \
    "${headers[@]}" \
    "$api/actions/runs/$run_id")"
  status="$(jq -r '.status' <<<"$run")"
  conclusion="$(jq -r '.conclusion // ""' <<<"$run")"

  echo "Target run $run_id: status=$status conclusion=${conclusion:-pending}"
  if [[ "$status" == "completed" ]]; then
    if [[ "$conclusion" == "success" ]]; then
      echo "Target workflow succeeded: $run_url"
      echo "- [$TARGET_REPOSITORY/$workflow]($run_url)" >> "$GITHUB_STEP_SUMMARY"
      exit 0
    fi
    echo "Target workflow failed with conclusion '$conclusion': $run_url" >&2
    exit 1
  fi

  sleep 15
done

echo "Timed out waiting for target workflow completion: $run_url" >&2
exit 1
