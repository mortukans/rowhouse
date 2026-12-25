#!/bin/bash
# R01 review capture on the owner's Mac mini (same capture script as .github/workflows/review.yml).
# Which part runs: first word of .github/mac-part.txt
#   smoke   build + one screenshot + one short autoplay video
#   tests   clean build log + unit tests (logs/build.txt, logs/tests.txt)
#   screens all screenshots (390 / 375 / 440)
#   videos  UI-test recordings; optional method names after the word, e.g. "videos test01FirstStart test02AdsLevels4to8"
#   perf    speed pass (levels 1, 140, 300)
#   hang    start while iOS's notification service does not answer (logs/hang-*.txt, screens/hang-*.png)
# Parts can be joined with +, e.g. "tests+screens" or "videos+perf test05FailAndRevive test06Modes".
# Simulators: $SIMULATOR_ID is used for the 390 set only if it is 390 x 844 points; others are created by ID
# by review-capture.sh and deleted on exit. Exit code = the capture script's (0 = everything captured).
set -uo pipefail
cd "$(dirname "$0")/../app" || exit 1

LINE=$(head -1 ../.github/mac-part.txt 2>/dev/null || echo smoke)
PART=$(echo "$LINE" | awk '{print $1}')
PART=${PART:-smoke}
VIDEO_TESTS=$(echo "$LINE" | cut -s -d' ' -f2-)
OUT="$RESULTS_DIR"
mkdir -p "$OUT/logs"

{
  echo "part: $LINE"
  echo "git commit: $(git rev-parse HEAD 2>/dev/null || echo unknown)"
  xcodebuild -version
  sw_vers
  echo "machine: owner's Mac mini (shared with other jobs; speed numbers are not reliable)"
} > "$OUT/BUILD-INFO.txt"
cat "$OUT/BUILD-INFO.txt"

xcodegen generate || exit 1

XC=(-project Rowhouse.xcodeproj -configuration Debug -destination "id=$SIMULATOR_ID"
    -derivedDataPath "$DERIVED_DATA" -clonedSourcePackagesDirPath "$PACKAGES_DIR" CODE_SIGNING_ALLOWED=NO)

RC_ALL=0
run_tests() {
  xcodebuild clean build -scheme Rowhouse "${XC[@]}" 2>&1 | tee "$OUT/logs/build.txt"
  grep -qF "** BUILD SUCCEEDED **" "$OUT/logs/build.txt" || return 1
  xcodebuild test -scheme Rowhouse "${XC[@]}" -only-testing:RowhouseTests -parallel-testing-enabled NO 2>&1 | tee "$OUT/logs/tests.txt"
  grep -qE "\*\* TEST (EXECUTE )?SUCCEEDED \*\*" "$OUT/logs/tests.txt"
}
case "+$PART+" in *+tests+*) run_tests || RC_ALL=1 ;; esac

# From lickety-frogs/.github/mac-tests.sh. The service is stopped only in the simulator made here.
run_hang() {
  local rt type u k d p n bad=0
  xcodebuild build -scheme Rowhouse "${XC[@]}" > "$OUT/logs/build-hang.txt" 2>&1 || return 1
  mkdir -p "$OUT/screens"
  rt=$(xcrun simctl list devices -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print(next(r for r,v in d.items() for x in v if x['udid']=='$SIMULATOR_ID'))")
  type=$(xcrun simctl list devices -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print(next(x['deviceTypeIdentifier'] for v in d.values() for x in v if x['udid']=='$SIMULATOR_ID'))")
  u=$(xcrun simctl create "RH-hang-$$" "$type" "$rt") || return 1
  xcrun simctl boot "$u"; xcrun simctl bootstatus "$u" -b > /dev/null
  xcrun simctl install "$u" "$DERIVED_DATA/Build/Products/Debug-iphonesimulator/Rowhouse.app" || bad=1
  pids() { xcrun simctl spawn "$u" launchctl list | awk 'tolower($3) ~ /usernotif/ && $1 ~ /^[0-9]+$/ {print $1}'; }
  for k in normal frozen1 frozen2; do
    xcrun simctl terminate "$u" lv.rowhouse.app 2>/dev/null
    [ "$k" = frozen1 ] && for d in $(pids); do ps -o pid=,command= -p "$d" | tee -a "$OUT/logs/hang-stopped.txt"; kill -STOP "$d"; done
    p=$(xcrun simctl launch "$u" lv.rowhouse.app | awk '{print $2}'); sleep 12
    sample "$p" 1 -file "$OUT/logs/hang-$k.txt" > /dev/null 2>&1 || bad=1
    xcrun simctl io "$u" screenshot "$OUT/screens/hang-$k.png" > /dev/null 2>&1 || bad=1
    # Only the main thread's own lines: the next thread's header can name the notification service too.
    n=$(awk '/^    [0-9]+ Thread/ {m = /com.apple.main-thread/} m' "$OUT/logs/hang-$k.txt" | grep -c -iE 'UNUserNotification|removePending')
    echo "$k main thread in the notification service: $n" | tee -a "$OUT/logs/hang-facts.txt"
    [ "$n" = 0 ] || bad=1
  done
  for d in $(pids); do kill -CONT "$d"; done
  xcrun simctl shutdown "$u" > /dev/null 2>&1; xcrun simctl delete "$u" > /dev/null 2>&1
  [ -s "$OUT/logs/hang-stopped.txt" ] || { echo "no service was stopped: proves nothing"; bad=1; }
  return $bad
}
case "+$PART+" in *+hang+*) run_hang || RC_ALL=1 ;; esac
PART=$(echo "$PART" | tr '+' '\n' | grep -vE '^(tests|hang)$' | tr '\n' '+' | sed 's/+$//')
[ -z "$PART" ] && exit $RC_ALL

xcodebuild build-for-testing -scheme RowhouseReview "${XC[@]}" 2>&1 | tee "$OUT/logs/build-review.txt"
grep -qF "** TEST BUILD SUCCEEDED **" "$OUT/logs/build-review.txt" || exit 1

APP="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/Rowhouse.app"
XCTESTRUN=$(ls "$DERIVED_DATA"/Build/Products/RowhouseReview_*.xctestrun 2>/dev/null | head -1)

# Use the given clean simulator for the 390 set only when it really is 390 points wide (iPhone 16e class).
SIM_390=""
TYPE=$(xcrun simctl list devices -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print(next((x['deviceTypeIdentifier'] for v in d.values() for x in v if x['udid']=='$SIMULATOR_ID'),''))")
case "$TYPE" in *iPhone-16e*|*iPhone-14|*iPhone-13|*iPhone-13-Pro|*iPhone-12|*iPhone-12-Pro) SIM_390="$SIMULATOR_ID" ;; esac
echo "given simulator type: $TYPE (used for 390: ${SIM_390:-no})"

# One capture-script call for all remaining parts, so console/ads/perf logs cover all of them.
APP="$APP" XCTESTRUN="$XCTESTRUN" OUT="$OUT" RECORD_VIDEOS=true PART="$(echo "$PART" | tr '+' ',')" \
  VIDEO_TESTS="$VIDEO_TESTS" SIM_390="$SIM_390" bash Scripts/review-capture.sh
RC=$?
echo "review-capture.sh exit code: $RC"
[ $RC -ne 0 ] && RC_ALL=1
exit $RC_ALL
