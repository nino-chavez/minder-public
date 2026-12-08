#!/bin/zsh

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: tools/capture-app-store-screenshots.sh [iphone|ipad|all]

Captures local, synthetic-fixture screenshots only. It never signs, uploads, or
contacts App Store Connect. Output is written to:
  .artifacts/app-store-screenshots/iphone
  .artifacts/app-store-screenshots/ipad

See docs/release/app-store-assets/README.md for the release package and creative review.
EOF
}

case "${1:-all}" in
  iphone|ipad|all) target="${1:-all}" ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 64 ;;
esac

script_dir="${0:A:h}"
repo_root="${script_dir:h}"
project="$repo_root/ios/Minder/Minder.xcodeproj"
test_name="AppStoreScreenshotUITests"
# An explicit output root lets layout checks recapture candidates without
# replacing the staged release assets that are awaiting creative approval.
assets_root="${MINDER_SCREENSHOT_OUTPUT_ROOT:-$repo_root/.artifacts/app-store-screenshots}"
result_root="$(mktemp -d "${TMPDIR%/}/minder-app-store-screenshots.XXXXXX")"
typeset -a overridden_simulators
overridden_simulators=()

clear_status_bar_overrides() {
  local udid
  for udid in "${overridden_simulators[@]}"; do
    xcrun simctl status_bar "$udid" clear >/dev/null 2>&1 || true
  done
}
trap clear_status_bar_overrides EXIT INT TERM

prepare_status_bar() {
  local destination="$1"
  local udid
  # MINDER_SCREENSHOT_RUNTIME (e.g. iOS-26-5) pins the runtime when a device name
  # exists on several, such as a beta runtime whose test runner will not launch.
  udid="$(xcrun simctl list devices available -j | jq -r --arg name "$destination" --arg rt "${MINDER_SCREENSHOT_RUNTIME:-}" '
    [.devices | to_entries[] | select(.key | contains($rt)) | .value[] | select(.name == $name)][0].udid // empty
  ')"
  if [[ -z "$udid" ]]; then
    echo "Could not find the requested simulator: $destination" >&2
    return 69
  fi

  xcrun simctl boot "$udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override \
    --time "9:41" \
    --dataNetwork wifi \
    --wifiMode active \
    --wifiBars 3 \
    --cellularMode active \
    --cellularBars 4 \
    --batteryState charged \
    --batteryLevel 100
  overridden_simulators+=("$udid")
}

validate_candidate() {
  local family="$1"
  local image="$2"
  local width height has_alpha dimensions accepted="no"

  width="$(sips -g pixelWidth "$image" 2>/dev/null | awk '/pixelWidth/{print $2}')"
  height="$(sips -g pixelHeight "$image" 2>/dev/null | awk '/pixelHeight/{print $2}')"
  has_alpha="$(sips -g hasAlpha "$image" 2>/dev/null | awk '/hasAlpha/{print tolower($2)}')"
  dimensions="${width}x${height}"

  case "$family:$dimensions" in
    iphone:1260x2736|iphone:1290x2796|iphone:1320x2868) accepted="yes" ;;
    ipad:2064x2752|ipad:2048x2732) accepted="yes" ;;
  esac

  if [[ "$accepted" != "yes" ]]; then
    echo "Rejected $family candidate with unsupported dimensions $dimensions. Check Apple's current screenshot specifications." >&2
    return 65
  fi
  if [[ "$has_alpha" == "yes" ]]; then
    echo "Rejected $family candidate because Apple screenshots cannot contain an alpha channel." >&2
    return 65
  fi

  print -r -- "$dimensions"
}

capture() {
  local family="$1"
  local destination="$2"
  local output="$assets_root/$family"
  local result_bundle="$result_root/$family.xcresult"
  local exported="$result_root/$family-export"
  local staged="$result_root/$family-staged"

  mkdir -p "$assets_root"
  if [[ -d "$output" ]] && find "$output" -maxdepth 1 -type f -name '*.png' -print -quit | grep -q .; then
    echo "Refusing to overwrite existing screenshots in $output. Move or remove them explicitly before recapturing." >&2
    exit 73
  fi

  echo "Capturing $family on $destination"
  prepare_status_bar "$destination"
  local udid="${overridden_simulators[-1]}"
  local build_log="$result_root/$family.log"
  if ! xcodebuild test \
    -project "$project" \
    -scheme Minder \
    -destination "platform=iOS Simulator,id=$udid" \
    -only-testing:"MinderUITests/$test_name" \
    -parallel-testing-enabled NO \
    -resultBundlePath "$result_bundle" \
    >"$build_log" 2>&1; then
    tail -n 80 "$build_log" >&2
    echo "Capture failed; result bundle retained: $result_bundle" >&2
    exit 1
  fi

  xcrun xcresulttool export attachments --path "$result_bundle" --output-path "$exported"
  mkdir -p "$staged"
  local -a attachment_names slot_names
  attachment_names=(01-today 02-activity-review 03-task-review 04-shared-review)
  slot_names=(today activity-review task-review shared-review)
  local index attachment_name slot_name exported_file dimensions destination_name
  for index in {1..4}; do
    attachment_name="${attachment_names[$index]}"
    slot_name="${slot_names[$index]}"
    exported_file="$(jq -r --arg name "$attachment_name" '
      .[] | .attachments[]
      | select(.suggestedHumanReadableName | startswith($name + "_"))
      | .exportedFileName
    ' "$exported/manifest.json" | head -n 1)"
    if [[ -z "$exported_file" || ! -f "$exported/$exported_file" ]]; then
      echo "Missing $attachment_name attachment for $family. Results retained: $result_bundle" >&2
      exit 70
    fi
    dimensions="$(validate_candidate "$family" "$exported/$exported_file")"
    destination_name="minder-v1-${family}-${slot_name}-0${index}-${dimensions}.png"
    cp "$exported/$exported_file" "$staged/$destination_name"
  done
  mkdir -p "$output"
  cp "$staged"/*.png "$output/"
  echo "Saved ${#attachment_names} synthetic candidates to $output"
}

case "$target" in
  iphone)
    capture iphone "iPhone 17 Pro Max"
    ;;
  ipad)
    capture ipad "iPad Pro 13-inch (M5)"
    ;;
  all)
    capture iphone "iPhone 17 Pro Max"
    capture ipad "iPad Pro 13-inch (M5)"
    ;;
esac
