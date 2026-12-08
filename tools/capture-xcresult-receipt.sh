#!/bin/zsh

set -euo pipefail

if (( $# < 3 || $# > 4 )); then
  echo "usage: $0 <evidence-id> <source-ref> <result-bundle> [receipt-suffix]" >&2
  exit 64
fi

evidence_id="$1"
source_ref="$2"
result_bundle="$3"
receipt_suffix="${4:-}"

if [[ ! "$evidence_id" =~ '^[A-Z0-9-]+$' ]]; then
  echo "evidence-id must contain only uppercase letters, numbers, and hyphens" >&2
  exit 64
fi

if [[ ! "$source_ref" =~ '^[0-9a-f]{7,40}$' ]]; then
  echo "source-ref must be a 7-40 character lowercase git object name" >&2
  exit 64
fi

if [[ ! -d "$result_bundle" || "${result_bundle:t}" != *.xcresult ]]; then
  echo "result bundle does not exist or is not an .xcresult directory: $result_bundle" >&2
  exit 66
fi

script_dir="${0:A:h}"
repo_root="${script_dir:h}"
receipt_dir="$repo_root/docs/evidence/xcresult"
receipt_name="${evidence_id:l}${receipt_suffix:+-${receipt_suffix:l}}.json"
receipt_path="$receipt_dir/$receipt_name"
captured_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
raw_artifact_name="${result_bundle:t}"
raw_parent_name="${result_bundle:h:t}"

mkdir -p "$receipt_dir"

if [[ -e "$receipt_path" ]]; then
  echo "receipt already exists; remove or rename it explicitly before recapturing: $receipt_path" >&2
  exit 73
fi

summary_file="$(mktemp -t minder-xcresult-summary)"
receipt_file="$(mktemp -t minder-xcresult-receipt)"
trap 'rm -f "$summary_file" "$receipt_file"' EXIT

xcrun xcresulttool get test-results summary --path "$result_bundle" > "$summary_file"

jq -e '
  .result and
  (.totalTestCount | type == "number") and
  (.passedTests | type == "number") and
  (.failedTests | type == "number") and
  (.skippedTests | type == "number")
' "$summary_file" >/dev/null

jq -n \
  --arg evidenceId "$evidence_id" \
  --arg sourceRef "$source_ref" \
  --arg capturedAt "$captured_at" \
  --arg rawArtifactName "$raw_artifact_name" \
  --arg rawParentName "$raw_parent_name" \
  --slurpfile summary "$summary_file" \
  '{
    receiptSchemaVersion: 1,
    evidenceId: $evidenceId,
    sourceRef: $sourceRef,
    sourceRefAuthority: "requirements traceability ledger; the xcresult does not embed the git SHA",
    capturedAt: $capturedAt,
    rawArtifactName: $rawArtifactName,
    rawParentName: $rawParentName,
    rawArtifactRetention: "deleted after receipt verification",
    summary: $summary[0]
  }' > "$receipt_file"

mv "$receipt_file" "$receipt_path"
echo "$receipt_path"
