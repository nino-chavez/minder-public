#!/bin/zsh
# Records Today's motion paths (MotionRecordingUITests) on an iPhone 17 Pro simulator, iOS 26.5.
# Usage: scripts/record-motion.sh <label> [reduce]
# Output: .artifacts/motion/<label>/motion.mp4 and marks.txt (MOTION-MARK lines as seconds from
# the start of the recording). Pass `reduce` as the second argument to turn on Reduce Motion
# first; the simulator is rebooted so the app reads the setting at launch. The script turns it
# back off at the end.
set -euo pipefail
LABEL=${1:?usage: record-motion.sh <label> [reduce]}
REDUCE=${2:-}
SIM_NAME=${MINDER_MOTION_SIM_NAME:-Minder motion}
SIM_TYPE=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
SIM_RUNTIME=com.apple.CoreSimulator.SimRuntime.iOS-26-5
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
ROOT=${0:A:h:h}
OUT=$ROOT/.artifacts/motion/$LABEL
mkdir -p $OUT
cd $ROOT/ios/Minder

xcrun simctl boot $DEVICE 2>/dev/null || true
xcrun simctl bootstatus $DEVICE -b >/dev/null
xcrun simctl spawn $DEVICE defaults write com.apple.Accessibility ReduceMotionEnabled -bool $([[ $REDUCE == reduce ]] && echo true || echo false)
xcrun simctl shutdown $DEVICE
xcrun simctl boot $DEVICE
xcrun simctl bootstatus $DEVICE -b >/dev/null
echo "ReduceMotionEnabled=$(xcrun simctl spawn $DEVICE defaults read com.apple.Accessibility ReduceMotionEnabled)" | tee $OUT/settings.txt
xcrun simctl status_bar $DEVICE clear
xcrun simctl status_bar $DEVICE override --time "2026-09-23T14:41:00.000Z" --dataNetwork wifi --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

xcodebuild build-for-testing -project Minder.xcodeproj -scheme Minder \
  -destination "id=$DEVICE" -derivedDataPath $ROOT/.artifacts/derived-data/motion > $OUT/build.log 2>&1

rm -f $OUT/motion.mp4
xcrun simctl io $DEVICE recordVideo --codec=h264 --force $OUT/motion.mp4 > $OUT/record.log 2>&1 &
REC=$!
for _ in {1..100}; do grep -q "Recording started" $OUT/record.log 2>/dev/null && break; sleep 0.05; done
START=$(python3 -c 'import time;print(time.time())')
grep -q "Recording started" $OUT/record.log || { echo "recorder did not start; see $OUT/record.log"; kill -INT $REC; exit 1; }
sleep 1

# -parallel-testing-enabled NO: otherwise xcodebuild runs the test on a clone of the device
# and the recorder films the idle original.
TEST_RUNNER_MINDER_RECORD_MOTION=1 xcodebuild test-without-building -project Minder.xcodeproj -scheme Minder \
  -destination "id=$DEVICE" -parallel-testing-enabled NO -collect-test-diagnostics never \
  -derivedDataPath $ROOT/.artifacts/derived-data/motion \
  -only-testing:MinderUITests/MotionRecordingUITests/testRecordTodayMotion > $OUT/test.log 2>&1 || true

kill -INT $REC; wait $REC 2>/dev/null || true
if [[ $REDUCE == reduce ]]; then
  xcrun simctl spawn $DEVICE defaults write com.apple.Accessibility ReduceMotionEnabled -bool false
fi
grep -q "passed" <(grep "Test Case.*testRecordTodayMotion" $OUT/test.log) || { echo "motion test did not pass; see $OUT/test.log"; exit 1; }
grep -o "MOTION-MARK [a-z0-9-]* [0-9.]*" $OUT/test.log | awk -v s=$START '{printf "%s %.2f\n", $2, $3 - s}' > $OUT/marks.txt
cat $OUT/marks.txt
