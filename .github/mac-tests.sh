#!/bin/bash
# R01 review capture on the owner's Mac mini (same capture script as .github/workflows/review.yml).
# Which part runs: first word of .github/mac-part.txt
#   smoke   build + one screenshot + one short autoplay video
#   tests   clean build log + unit tests (logs/build.txt, logs/tests.txt)
#   screens all screenshots (390 / 375 / 440)
#   videos  UI-test recordings; optional method names after the word, e.g. "videos test01FirstStart test02AdsLevels4to8"
#   perf    speed pass (levels 1, 140, 300)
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

if [ "$PART" = tests ]; then
  xcodebuild clean build -scheme Rowhouse "${XC[@]}" 2>&1 | tee "$OUT/logs/build.txt"
  grep -qF "** BUILD SUCCEEDED **" "$OUT/logs/build.txt" || exit 1
  xcodebuild test -scheme Rowhouse "${XC[@]}" -only-testing:RowhouseTests -parallel-testing-enabled NO 2>&1 | tee "$OUT/logs/tests.txt"
  grep -qE "\*\* TEST (EXECUTE )?SUCCEEDED \*\*" "$OUT/logs/tests.txt"
  exit $?
fi

xcodebuild build-for-testing -scheme RowhouseReview "${XC[@]}" 2>&1 | tee "$OUT/logs/build-review.txt"
grep -qF "** TEST BUILD SUCCEEDED **" "$OUT/logs/build-review.txt" || exit 1

APP="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/Rowhouse.app"
XCTESTRUN=$(ls "$DERIVED_DATA"/Build/Products/RowhouseReview_*.xctestrun 2>/dev/null | head -1)

# Use the given clean simulator for the 390 set only when it really is 390 points wide (iPhone 16e class).
SIM_390=""
TYPE=$(xcrun simctl list devices -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print(next((x['deviceTypeIdentifier'] for v in d.values() for x in v if x['udid']=='$SIMULATOR_ID'),''))")
case "$TYPE" in *iPhone-16e*|*iPhone-14|*iPhone-13|*iPhone-13-Pro|*iPhone-12|*iPhone-12-Pro) SIM_390="$SIMULATOR_ID" ;; esac
echo "given simulator type: $TYPE (used for 390: ${SIM_390:-no})"

APP="$APP" XCTESTRUN="$XCTESTRUN" OUT="$OUT" RECORD_VIDEOS=true PART="$PART" VIDEO_TESTS="$VIDEO_TESTS" SIM_390="$SIM_390" \
  bash Scripts/review-capture.sh
RC=$?
echo "review-capture.sh exit code: $RC"
exit $RC
