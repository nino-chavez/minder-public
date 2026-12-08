#!/bin/zsh
# Records the scripted Today tour (MarketingTourUITests) on a 6.9" simulator.
# Output: .artifacts/tour/master.mp4, .artifacts/tour/marks.txt (TOUR-MARK lines as
# seconds from the start of the recording), and .artifacts/tour/walkthrough/ (a
# render-kit walkthrough manifest; each step gains `at`, seconds into master.mp4).
set -euo pipefail
# The simulator is found (or created) by name, so this runs on any Mac. iPhone 17 Pro Max is
# the App Store 6.9" class; iOS 26.5 because the iOS 27 test runner would not launch
# (2026-09-23). Pass a UDID as $1 to use a different device.
SIM_NAME=${MINDER_TOUR_SIM_NAME:-Minder tour}
SIM_TYPE=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max
SIM_RUNTIME=${MINDER_TOUR_SIM_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-26-5}
if [[ -n ${1:-} ]]; then
  DEVICE=$1
else
  DEVICE=$(xcrun simctl list devices -j | python3 -c "
import json, sys
name, runtime = sys.argv[1], sys.argv[2]
for rt, devs in json.load(sys.stdin)['devices'].items():
    if rt == runtime:
        for d in devs:
            if d['name'] == name and d.get('isAvailable', True):
                print(d['udid']); raise SystemExit
" "$SIM_NAME" "$SIM_RUNTIME")
  if [[ -z $DEVICE ]]; then
    DEVICE=$(xcrun simctl create "$SIM_NAME" $SIM_TYPE $SIM_RUNTIME)
    echo "created simulator \"$SIM_NAME\" ($DEVICE)"
  fi
fi
ROOT=${0:A:h:h}
OUT=$ROOT/.artifacts/tour
mkdir -p $OUT
cd $ROOT/ios/Minder

xcrun simctl boot $DEVICE 2>/dev/null || true
xcrun simctl bootstatus $DEVICE -b >/dev/null
# The store sample day is anchored at 9:41; the status bar matches it. simctl wants
# UTC with milliseconds and shows it in the Mac's time zone (14:41Z is 9:41 Central).
# Clear first: an override set on top of an older one can keep showing the old time.
xcrun simctl status_bar $DEVICE clear
xcrun simctl status_bar $DEVICE override --time "2026-09-23T14:41:00.000Z" --dataNetwork wifi --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

xcodebuild build-for-testing -project Minder.xcodeproj -scheme Minder \
  -destination "id=$DEVICE" -derivedDataPath $ROOT/.artifacts/derived-data > $OUT/build.log 2>&1

rm -f $OUT/master.mp4
xcrun simctl io $DEVICE recordVideo --codec=h264 --force $OUT/master.mp4 > $OUT/record.log 2>&1 &
REC=$!
# Anchor manifest times to the recording's first frame: take START the moment the recorder
# reports it has started, not after a fixed sleep. With a fixed sleep, every `at` came out
# 0.6-1.2 s early against the video (measured 2026-09-24, PR #39 review).
for _ in {1..100}; do grep -q "Recording started" $OUT/record.log 2>/dev/null && break; sleep 0.05; done
START=$(python3 -c 'import time;print(time.time())')
grep -q "Recording started" $OUT/record.log || { echo "recorder did not start; see $OUT/record.log"; kill -INT $REC; exit 1; }
sleep 1   # let the first frames land before the test starts driving the app

# -parallel-testing-enabled NO: otherwise xcodebuild runs the test on a clone
# of the device and the recorder films the idle original.
rm -rf $OUT/walkthrough
TEST_RUNNER_MINDER_RECORD_TOUR=1 TEST_RUNNER_MINDER_TOUR_OUT=$OUT/walkthrough xcodebuild test-without-building -project Minder.xcodeproj -scheme Minder \
  -destination "id=$DEVICE" -parallel-testing-enabled NO -derivedDataPath $ROOT/.artifacts/derived-data \
  -only-testing:MinderUITests/MarketingTourUITests/testRecordTodayTour > $OUT/test.log 2>&1 || true

kill -INT $REC; wait $REC 2>/dev/null || true
grep -q "passed" <(grep "Test Case.*testRecordTodayTour" $OUT/test.log) || { echo "tour test did not pass; see $OUT/test.log"; exit 1; }
grep -o "TOUR-MARK [a-z0-9-]* [0-9.]*" $OUT/test.log | awk -v s=$START '{printf "%s %.2f\n", $2, $3 - s}' > $OUT/marks.txt
cat $OUT/marks.txt
python3 - "$OUT/walkthrough/today.interactive.json" "$START" <<'PY'
import json, sys
path, start = sys.argv[1], float(sys.argv[2])
m = json.load(open(path))
for s in m["steps"]:
    s["at"] = round(s.pop("atEpoch") - start, 2)
json.dump(m, open(path, "w"), indent=2, sort_keys=True)
print(f"manifest: {len(m['steps'])} steps, logical {m['width']:.0f}x{m['height']:.0f}")
PY
