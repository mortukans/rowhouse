#!/bin/bash
# R01 review capture (docs/review/R01-CONTRACT.md, docs/review/PROMPT-REVIEW-HANDOFF.md sections 4, 5, 7).
# Runs on a GitHub macOS runner, called by .github/workflows/review.yml after the app and tests are built.
#
#   APP=<path>/Rowhouse.app XCTESTRUN=<path>/RowhouseReview_....xctestrun OUT=<dir> RECORD_VIDEOS=true \
#     app/Scripts/review-capture.sh
#
# Makes:  $OUT/screens/390, $OUT/screens/375, $OUT/screens/440   (PNG straight from simctl, not resized)
#         $OUT/screens/375-xxxl (375 key set at the largest standard text size), <size>/launch-screen.png
#         $OUT/video/NN-name.mp4                                    (one per UI test, on the 390 simulator)
#         $OUT/logs/uitests.txt, console-raw.txt, ads-log.txt, performance-raw.txt, crashes/, capture.txt
# Every step is tolerant: one failure does not stop the rest. Bash 3.2 (macOS) compatible.

# ---------------------------------------------------------------- settings (edit here)
# UI tests to record, in order: "<method> <video file name>". test01 gets a fresh install first.
TESTS="
test01FirstStart 01-first-start.mp4
test02AdsLevels4to8 02-ads-levels-4-to-8.mp4
test03NewRules 03-new-rules.mp4
test04HardLevel 04-hard-level.mp4
test05FailAndRevive 05-fail-and-revive.mp4
test06Modes 06-modes.mp4
test07AllMenus 07-all-menus.mp4
test08Stress 08-stress.mp4
test09AdsLog1to20 09-ads-log-levels-1-to-20.mp4
test10ResultButtons 10-result-buttons-b003.mp4
testA2WinPause A2-win-pause.mp4
testA2WinKill A2-win-kill.mp4
testA3ClassicKillAtOffer A3-classic-kill.mp4
testA4StreetAndDailyKillAtOffer A4-street-daily-kill.mp4
testR03ReplayCard R03-replay-card.mp4
testReminderSwitch R04-reminder.mp4
"
# R02 RETEST B: the 375 key set again at the largest standard text size (screens/375-xxxl).
XXXL_ARGS="-UIPreferredContentSizeCategoryName UICTContentSizeCategoryXXXL"
TEST_TARGET="RowhouseUITests"
TEST_CLASS="ReviewTests"
TEST_TIME_LIMIT=1900                      # seconds per UI test (xcodebuild allowance)

# Dedicated speed pass: "<label> <seconds> <launch arguments>" (launched with simctl, no taps).
# Endless (Classic) needs a tap on the Street, so it is not in this list: its [PERF] lines come from test06
# if the UI test passes -perflog (see the note written into performance-raw.txt).
PERF_RUNS="
level-001 60 -preview -screen play -level 1 -moves 0 -autoplay -perflog
level-140 60 -preview -screen play -level 140 -moves 0 -autoplay -perflog
level-300 60 -preview -screen play -level 300 -moves 0 -autoplay -perflog
classic-5min 330 -preview -screen classic -moves 0 -autoplay -perflog
"

BUNDLE_ID="lv.rowhouse.app"
PROCESS_NAME="Rowhouse"
SHOTS_FILE="$(cd "$(dirname "$0")" && pwd)/review-shots.txt"

# Device types per size, first one found wins (all have that screen size in points).
TYPES_390="iPhone 16e|iPhone 14|iPhone 13|iPhone 13 Pro|iPhone 12|iPhone 12 Pro"
TYPES_375="iPhone SE (3rd generation)|iPhone SE (2nd generation)|iPhone 8"
TYPES_440="iPhone 16 Pro Max|iPhone 17 Pro Max"

# ---------------------------------------------------------------- inputs
OUT="${OUT:-out}"
RECORD_VIDEOS="${RECORD_VIDEOS:-true}"
APP="${APP:-}"
# PART: all | smoke | screens | videos | perf   (the Mac mini splits the run to stay under 2 h)
PART="${PART:-all}"
# VIDEO_TESTS: optional subset of method names (space separated) for PART=videos
VIDEO_TESTS="${VIDEO_TESTS:-}"
# SIM_390: optional existing 390 simulator id (not created, not deleted here)
SIM_390="${SIM_390:-}"
FAILS=0
fail() { FAILS=$((FAILS + 1)); say "FAIL: $*"; }
CREATED=""
cleanup() {
  for id in $CREATED; do
    xcrun simctl shutdown "$id" > /dev/null 2>&1 || true
    xcrun simctl delete "$id" > /dev/null 2>&1 || true
  done
}
trap cleanup EXIT
XCTESTRUN="${XCTESTRUN:-}"

mkdir -p "$OUT/screens/390" "$OUT/screens/375" "$OUT/screens/440" "$OUT/video" "$OUT/logs/crashes"
OUT="$(cd "$OUT" && pwd)"
LOGS="$OUT/logs"
CAPLOG="$LOGS/capture.txt"
START_ALL=$(date +%s)

say() { echo "[capture $(date +%H:%M:%S)] $*" | tee -a "$CAPLOG"; }
step_start() { STEP_NAME="$1"; STEP_T0=$(date +%s); say "=== $1 ..."; }
step_end() { say "=== $STEP_NAME done in $(( $(date +%s) - STEP_T0 )) s"; }

if [ -z "$APP" ] || [ ! -d "$APP" ]; then
  say "ERROR: APP not found ('$APP'). Nothing to capture."
  exit 1
fi
say "App: $APP"
say "xctestrun: ${XCTESTRUN:-none}"
say "Record videos: $RECORD_VIDEOS"

# ---------------------------------------------------------------- simulators
# pick_device "<name1|name2|...>"  ->  prints "typeId|runtimeId|typeName|runtimeName" (newest iOS runtime first)
pick_device() {
  python3 - "$1" <<'PY'
import json, subprocess, sys
names = [n for n in sys.argv[1].split("|") if n]
def j(kind):
    return json.loads(subprocess.check_output(["xcrun", "simctl", "list", kind, "-j"]))[kind]
def ver(r):
    out = []
    for p in r.get("version", "0").split("."):
        try: out.append(int(p))
        except ValueError: out.append(0)
    return out
runtimes = [r for r in j("runtimes")
            if r.get("isAvailable", True) and (r.get("platform") == "iOS" or r.get("name", "").startswith("iOS"))]
runtimes.sort(key=ver, reverse=True)
types = {d["name"]: d["identifier"] for d in j("devicetypes")}
for r in runtimes:
    supported = {d.get("identifier") for d in r.get("supportedDeviceTypes", [])}
    for n in names:
        if n in types and (not supported or types[n] in supported):
            print("%s|%s|%s|%s" % (types[n], r["identifier"], n, r.get("name", "")))
            sys.exit(0)
sys.exit(1)
PY
}

# make_sim <label> <type list>  ->  sets SIM_UDID, SIM_DESC
make_sim() {
  local label="$1" list="$2" pick type runtime tname rname
  SIM_UDID=""; SIM_DESC=""
  pick=$(pick_device "$list") || { say "No device type for $label (tried: $list)"; return 1; }
  type=$(echo "$pick" | cut -d'|' -f1); runtime=$(echo "$pick" | cut -d'|' -f2)
  tname=$(echo "$pick" | cut -d'|' -f3); rname=$(echo "$pick" | cut -d'|' -f4)
  SIM_UDID=$(xcrun simctl create "Review $label $tname $$" "$type" "$runtime") || { say "simctl create failed for $label"; return 1; }
  CREATED="$CREATED $SIM_UDID"
  SIM_DESC="$tname, $rname"
  say "Simulator $label: $SIM_DESC ($SIM_UDID)"
  echo "$label | $SIM_DESC | $SIM_UDID" >> "$LOGS/simulators-used.txt"
  return 0
}

boot_sim() {
  local udid="$1"
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b > /dev/null 2>&1 || true
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularMode active --cellularBars 4 || true
  xcrun simctl install "$udid" "$APP" || say "install failed on $udid"
  # Warm-up: the first launches after a fresh boot draw late (blank purple captures in run 1).
  xcrun simctl launch "$udid" "$BUNDLE_ID" -preview -screen street < /dev/null > /dev/null 2>&1 || true
  sleep 25
  xcrun simctl terminate "$udid" "$BUNDLE_ID" > /dev/null 2>&1 || true
}

# ---------------------------------------------------------------- screenshots
# shoot <udid> <folder> <section: main|key> [extra launch arguments]
# R02: pictures are taken by the UI test CaptureTests (XCUIApplication.launch brings the app to the front).
# `simctl launch` left the app "inactive" on the review Mac, and sheets opened after launch never showed.
# The extra arguments (e.g. $XXXL_ARGS) are added after every entry's own arguments; the folder can be any name
# (screens/375-xxxl), its base name names the result bundle and the log.
shoot() {
  local udid="$1" dir="$2" section="$3" extra="${4:-}" file args in_key="" wait_s list="" n=0
  mkdir -p "$dir"
  while read -r file args <&3; do
    case "$file" in
      "[key]") [ "$section" = "key" ] && in_key=1 || break; continue ;;
      ""|"#"*) continue ;;
    esac
    if [ "$section" = "key" ] && [ -z "$in_key" ]; then continue; fi
    case " $args " in
      *" -screen splash "*|*" -screen onboarding"*|*" -screen street "*|*" -screen daily "*|*" -screen residents "*|*" -screen shop "*|*" -screen settings "*) wait_s=6 ;;
      *" -screen pass"*|*" -screen gift "*|*" -screen ad"*|*" -screen levelcard "*|*" -screen residentcard "*) wait_s=6 ;;
      *) wait_s=12 ;;
    esac
    [ -n "$extra" ] && args="$args $extra"
    list="$list$file|$wait_s|$args;;"
    n=$((n + 1))
  done 3< "$SHOTS_FILE"
  say "$n pictures for $dir via CaptureTests${extra:+ (extra arguments: $extra)}"
  mkdir -p "$LOGS/xcresult"
  local res="$LOGS/xcresult/capture-$(basename "$dir")-$$.xcresult"
  rm -rf "$res"
  TEST_RUNNER_SHOTS="$list" xcodebuild test-without-building \
    -xctestrun "$XCTESTRUN" -destination "id=$udid" \
    -only-testing:"$TEST_TARGET/CaptureTests/testShots" \
    -resultBundlePath "$res" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 3600 -maximum-test-execution-time-allowance 3600 \
    < /dev/null > "$LOGS/capture-$(basename "$dir").txt" 2>&1 || fail "CaptureTests for $dir"
  local att="$LOGS/att-$(basename "$dir")"
  rm -rf "$att"; mkdir -p "$att"
  xcrun xcresulttool export attachments --path "$res" --output-path "$att" > /dev/null 2>&1 || fail "export attachments $dir"
  python3 - "$att" "$dir" <<'PY'
import json, os, re, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
path = os.path.join(src, "manifest.json")
count = 0
if os.path.exists(path):
    for test in json.load(open(path)):
        for a in test.get("attachments", []):
            m = re.match(r"shot-(.+?)(_\d+_[0-9A-Fa-f\-]+)?(\.png)?$", a.get("suggestedHumanReadableName", ""))
            if m:
                shutil.copy(os.path.join(src, a["exportedFileName"]), os.path.join(dst, m.group(1) + ".png"))
                count += 1
print("saved", count)
PY
  rm -rf "$att"
  local first
  first=$(ls "$dir"/*.png 2>/dev/null | head -1)
  [ -n "$first" ] && say "pixel size: $(sips -g pixelWidth -g pixelHeight "$first" 2>/dev/null | awk '/pixel/{printf "%s ", $2}')"
  say "$(ls "$dir"/*.png 2>/dev/null | wc -l | tr -d ' ') pictures in $dir"
}

# shoot_launch <udid> <folder>   (R02 RETEST B: the launch screen)
# CaptureTests cannot catch it (XCUIApplication.launch waits until the app is idle). Two cold starts with simctl:
# a picture 0.3 s and 0.8 s after `simctl launch` returns. The larger PNG (more drawn, not a blank frame) is kept as
# <folder>/launch-screen.png; both are kept in logs/launch-screen/ and the choice is written to capture.txt.
shoot_launch() {
  local udid="$1" dir="$2" size t keep="" best=0 bytes
  size=$(basename "$dir")
  mkdir -p "$LOGS/launch-screen" "$dir"
  for t in 0.3 0.8; do
    xcrun simctl terminate "$udid" "$BUNDLE_ID" > /dev/null 2>&1 || true
    sleep 2
    xcrun simctl launch "$udid" "$BUNDLE_ID" < /dev/null > /dev/null 2>&1 || { fail "launch-screen launch $size"; continue; }
    sleep "$t"
    xcrun simctl io "$udid" screenshot "$LOGS/launch-screen/$size-${t}s.png" < /dev/null > /dev/null 2>&1 \
      || { fail "launch-screen screenshot $size ${t}s"; continue; }
    bytes=$(wc -c < "$LOGS/launch-screen/$size-${t}s.png" | tr -d ' ')
    say "launch screen $size: picture ${t} s after simctl launch returned, $bytes bytes"
    if [ "$bytes" -gt "$best" ]; then best=$bytes; keep=$t; fi
  done
  xcrun simctl terminate "$udid" "$BUNDLE_ID" > /dev/null 2>&1 || true
  if [ -n "$keep" ]; then
    cp "$LOGS/launch-screen/$size-${keep}s.png" "$dir/launch-screen.png"
    say "launch screen $size: kept the ${keep} s picture (larger file = more drawn) as $(basename "$dir")/launch-screen.png"
  fi
}

# (never shut down all simulators: the machine may be shared)
want() { [ "$PART" = all ] && return 0; case ",$PART," in *",$1,"*) return 0 ;; esac; return 1; }

for SIZE in 375 440; do
  want screens || continue
  step_start "screenshots $SIZE"
  eval "LIST=\$TYPES_$SIZE"
  if make_sim "$SIZE" "$LIST"; then
    boot_sim "$SIM_UDID"
    shoot "$SIM_UDID" "$OUT/screens/$SIZE" key
    if [ "$SIZE" = 375 ]; then
      shoot "$SIM_UDID" "$OUT/screens/375-xxxl" key "$XXXL_ARGS"
    fi
    shoot_launch "$SIM_UDID" "$OUT/screens/$SIZE"
    xcrun simctl shutdown "$SIM_UDID" > /dev/null 2>&1 || true
  else
    echo "No $SIZE simulator could be made on this runner (tried: $LIST)" > "$OUT/screens/$SIZE/NOT-CAPTURED.txt"
  fi
  step_end
done

step_start "screenshots 390"
if [ -n "$SIM_390" ]; then
  SIM_UDID="$SIM_390"; SIM_DESC="given simulator $SIM_390"
  echo "390 | $SIM_DESC" >> "$LOGS/simulators-used.txt"
elif ! make_sim 390 "$TYPES_390"; then
  echo "No 390 x 844 simulator could be made on this runner (tried: $TYPES_390)" > "$OUT/screens/390/NOT-CAPTURED.txt"
  say "Stopping: no 390 simulator for screenshots, videos and logs."
  exit 1
fi
UDID="$SIM_UDID"
DEVICE_390="$SIM_DESC"
boot_sim "$UDID"
if want screens; then
  shoot "$UDID" "$OUT/screens/390" main
  shoot_launch "$UDID" "$OUT/screens/390"
elif [ "$PART" = smoke ]; then
  xcrun simctl launch "$UDID" "$BUNDLE_ID" -preview -screen street < /dev/null > /dev/null 2>&1 || fail "smoke launch"
  sleep 8
  xcrun simctl io "$UDID" screenshot "$OUT/screens/390/smoke-street.png" < /dev/null > /dev/null 2>&1 || fail "smoke screenshot"
fi
step_end

# ---------------------------------------------------------------- diag: why do preview boards freeze? (R02)
if [ "$PART" = diag ]; then
  mkdir -p "$OUT/diag"
  xcrun simctl spawn "$UDID" log stream --style compact --level debug \
    --predicate "process == \"$PROCESS_NAME\"" > "$LOGS/diag-console.txt" 2>&1 &
  DLOG=$!
  sleep 3
  for CASE in "play1|-screen play -level 1 -moves 0" "pause|-screen pause" "lost|-screen lost" "c140|-screen play -level 140 -moves 0"; do
    NAME=${CASE%%|*}; ARGS=${CASE#*|}
    say "diag $NAME: $ARGS"
    echo "[DIAG] start $NAME $(date '+%H:%M:%S')" >> "$LOGS/diag-marks.txt"
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
    # shellcheck disable=SC2086
    xcrun simctl launch "$UDID" "$BUNDLE_ID" -preview $ARGS -perflog < /dev/null > /dev/null 2>&1 || fail "diag launch $NAME"
    for T in 2 5 9 15 25; do
      sleep $(( T - ${PREV:-0} )); PREV=$T
      xcrun simctl io "$UDID" screenshot "$OUT/diag/$NAME-${T}s.png" < /dev/null > /dev/null 2>&1 || true
    done
    PREV=0
    xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | grep -i rowhouse >> "$LOGS/diag-marks.txt" || true
  done
  kill "$DLOG" 2>/dev/null || true
  grep -E "\[DIAG\]|\[PERF\]|\[RESULT\]|\[ROBOT\]|Fault|fault|hang|Hang|deadlock|watchdog|error" "$LOGS/diag-console.txt" | grep -v " Db " | head -3000 > "$LOGS/diag-filtered.txt" || true
  gzip -9 "$LOGS/diag-console.txt"
  say "diag done"
  exit 0
fi

# ---------------------------------------------------------------- console log (videos + speed pass)
step_start "console log stream"
xcrun simctl spawn "$UDID" log stream --style compact --level debug \
  --predicate "process == \"$PROCESS_NAME\"" > "$LOGS/console-raw.txt" 2>&1 &
LOG_PID=$!
sleep 3
say "log stream pid $LOG_PID"
step_end

# ---------------------------------------------------------------- videos (UI tests)
UITESTS_LOG="$LOGS/uitests.txt"
: > "$UITESTS_LOG"
if [ "$PART" = smoke ]; then
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/video/smoke.mp4" < /dev/null > "$LOGS/record-smoke.txt" 2>&1 &
  REC_PID=$!
  sleep 3
  xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" -uitest -startLevel 5 -autoplay -perflog -adlog < /dev/null > /dev/null 2>&1 || fail "smoke video launch"
  sleep 20
  kill -INT "$REC_PID" 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$REC_PID" 2>/dev/null || break; sleep 2; done
  wait "$REC_PID" 2>/dev/null || true
  [ -s "$OUT/video/smoke.mp4" ] || fail "smoke video empty"
elif ! want videos; then
  say "Videos not in this part ($PART)."
elif [ "$RECORD_VIDEOS" != "true" ]; then
  say "Videos skipped (record_videos = false)."
  echo "Videos not recorded: record_videos was false for this run." > "$OUT/video/NOT-RECORDED.txt"
elif [ -z "$XCTESTRUN" ] || [ ! -f "$XCTESTRUN" ]; then
  say "Videos skipped: no xctestrun file for the review UI tests."
  echo "Videos not recorded: the review UI test bundle did not build (see logs/build-review-tests.txt)." > "$OUT/video/NOT-RECORDED.txt"
else
  echo "$TESTS" | while read -r METHOD VIDEO; do
    [ -z "$METHOD" ] && continue
    if [ -n "$VIDEO_TESTS" ]; then case " $VIDEO_TESTS " in *" $METHOD "*) ;; *) continue ;; esac; fi
    step_start "video $VIDEO ($METHOD)"
    if [ "$METHOD" = "test01FirstStart" ]; then
      xcrun simctl terminate "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
      xcrun simctl uninstall "$UDID" "$BUNDLE_ID" || true
      xcrun simctl install "$UDID" "$APP" || say "install failed"
      # A fresh first start also means fresh system prompts (tracking, notifications).
      xcrun simctl privacy "$UDID" reset all "$BUNDLE_ID" > /dev/null 2>&1 || true
    fi
    xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/video/$VIDEO" < /dev/null > "$LOGS/record-$VIDEO.txt" 2>&1 &
    REC_PID=$!
    sleep 3
    {
      echo ""
      echo "================================================================ $METHOD -> $VIDEO"
      echo "start $(date '+%Y-%m-%d %H:%M:%S')"
    } >> "$UITESTS_LOG"
    xcodebuild test-without-building \
      -xctestrun "$XCTESTRUN" \
      -destination "id=$UDID" \
      -only-testing:"$TEST_TARGET/$TEST_CLASS/$METHOD" \
      -resultBundlePath "$LOGS/xcresult/$METHOD.xcresult" \
      -test-timeouts-enabled YES -default-test-execution-time-allowance "$TEST_TIME_LIMIT" \
      -maximum-test-execution-time-allowance "$TEST_TIME_LIMIT" \
      < /dev/null >> "$UITESTS_LOG" 2>&1
    RESULT=$?
    echo "end $(date '+%Y-%m-%d %H:%M:%S') exit=$RESULT" >> "$UITESTS_LOG"
    [ "$RESULT" -ne 0 ] && echo "$METHOD exit $RESULT" >> "$LOGS/uitest-failures.txt"
    sleep 2
    # SIGINT makes simctl finish the MP4. Fall back to TERM if it is still running after 20 s.
    kill -INT "$REC_PID" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$REC_PID" 2>/dev/null || break; sleep 2; done
    kill -0 "$REC_PID" 2>/dev/null && { say "recordVideo still running, sending TERM"; kill -TERM "$REC_PID" 2>/dev/null || true; }
    wait "$REC_PID" 2>/dev/null || true
    if [ -s "$OUT/video/$VIDEO" ]; then
      say "$VIDEO: $(du -h "$OUT/video/$VIDEO" | cut -f1), test exit $RESULT"
    else
      say "$VIDEO: no video file (see logs/record-$VIDEO.txt), test exit $RESULT"
    fi
    step_end
  done
  grep -E "Test Case .*(passed|failed)|error:|Executed [0-9]+ test" "$UITESTS_LOG" | sort -u > "$LOGS/uitests-summary.txt" || true
  # R02: the B-003 tries, B-005 consent order and B-027 Daily tab lines, for RETEST.md.
  grep -E "\[UITEST\] B-003 try|B-003 summary|B-005:|B-027:|N-R02-4" "$UITESTS_LOG" > "$LOGS/r02-checks.txt" || true
  # R02 RETEST A2-A4: one "[UITEST] R02-A<n> ...: PASS/FAIL (...)" line per check, plus the robot's endProbe lines.
  grep -E "\[UITEST\] (R02-A[0-9]|R03 |R04 |B-018:)" "$UITESTS_LOG" > "$LOGS/r02-retest-a.txt" || true
  grep -F "endProbe" "$LOGS/console-raw.txt" > "$LOGS/r02-endprobe.txt" 2>/dev/null || true
  # The loop above runs in a subshell: check its results here.
  [ -s "$LOGS/uitest-failures.txt" ] && fail "UI tests failed: $(tr '\n' ' ' < "$LOGS/uitest-failures.txt")"
  for PAIR in $(echo "$TESTS" | awk 'NF==2{print $1":"$2}'); do
    M=${PAIR%%:*}; V=${PAIR#*:}
    if [ -n "$VIDEO_TESTS" ]; then case " $VIDEO_TESTS " in *" $M "*) ;; *) continue ;; esac; fi
    [ -s "$OUT/video/$V" ] || fail "no video $V"
  done
fi

# ---------------------------------------------------------------- speed pass
step_start "speed pass"
want perf || PERF_RUNS=""
xcrun simctl terminate "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
echo "$PERF_RUNS" | while read -r LABEL SECS ARGS; do
  [ -z "$LABEL" ] && continue
  say "perf $LABEL: $SECS s with $ARGS"
  echo "[PERF-RUN] start $LABEL $(date '+%H:%M:%S') args: $ARGS" >> "$LOGS/perf-runs.txt"
  # shellcheck disable=SC2086
  xcrun simctl launch --terminate-running-process \
    --stdout="$LOGS/perf-$LABEL-stdout.txt" --stderr="$LOGS/perf-$LABEL-stderr.txt" \
    "$UDID" "$BUNDLE_ID" $ARGS < /dev/null > /dev/null 2>&1 || say "launch failed: $LABEL"
  sleep "$SECS"
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
  echo "[PERF-RUN] end $LABEL $(date '+%H:%M:%S')" >> "$LOGS/perf-runs.txt"
  sleep 2
done
step_end

sleep 2
kill "$LOG_PID" 2>/dev/null || true
wait "$LOG_PID" 2>/dev/null || true

# ---------------------------------------------------------------- ads + performance logs
step_start "ads and performance logs"
{
  echo "# ADS lines from the 390 simulator ($DEVICE_390), UI tests then speed pass."
  echo "# Source: xcrun simctl spawn log stream (logs/console-raw.txt)."
  grep -F "[ADS]" "$LOGS/console-raw.txt" || true
} > "$LOGS/ads-log.txt"
if [ "$(grep -c "^[^#].*\[ADS\]" "$LOGS/ads-log.txt")" = "0" ]; then
  echo "# No [ADS] lines in the log stream; lines from the speed-pass stdout/stderr:" >> "$LOGS/ads-log.txt"
  cat "$LOGS"/perf-*-std*.txt 2>/dev/null | grep -F "[ADS]" >> "$LOGS/ads-log.txt" || true
fi

{
  echo "# PERF lines, device: $DEVICE_390 (simulator on a GitHub macOS runner, not a real iPhone)."
  echo "# Speed pass runs (60 s each): level 1, level 140, level 300 with -autoplay -perflog."
  echo "# Endless/Classic: not in the speed pass (needs a tap on the Street); see the test06 PERF lines if present."
  echo "# Run markers: logs/perf-runs.txt. Source: logs/console-raw.txt."
  grep -F "[PERF]" "$LOGS/console-raw.txt" || true
} > "$LOGS/performance-raw.txt"
if [ "$(grep -c "^[^#].*\[PERF\]" "$LOGS/performance-raw.txt")" = "0" ]; then
  echo "# No [PERF] lines in the log stream; lines from the speed-pass stdout/stderr:" >> "$LOGS/performance-raw.txt"
  for f in "$LOGS"/perf-*-std*.txt; do
    [ -f "$f" ] || continue
    echo "## $(basename "$f")" >> "$LOGS/performance-raw.txt"
    grep -F "[PERF]" "$f" >> "$LOGS/performance-raw.txt" || true
  done
fi
say "ads lines: $(grep -c "^[^#].*\[ADS\]" "$LOGS/ads-log.txt"), perf lines: $(grep -c "^[^#].*\[PERF\]" "$LOGS/performance-raw.txt")"
step_end

# ---------------------------------------------------------------- crashes
step_start "crash reports"
find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 2 -iname "*$PROCESS_NAME*" -type f \
  -exec cp {} "$LOGS/crashes/" \; 2>/dev/null || true
for SIMDIR in "$HOME/Library/Developer/CoreSimulator/Devices"/*/data/Library/Logs; do
  [ -d "$SIMDIR" ] || continue
  find "$SIMDIR" -iname "*$PROCESS_NAME*" \( -name "*.ips" -o -name "*.crash" \) -type f \
    -exec cp {} "$LOGS/crashes/" \; 2>/dev/null || true
done
if [ -z "$(ls -A "$LOGS/crashes" 2>/dev/null)" ]; then
  echo "No crash reports for $PROCESS_NAME were found on the runner after all captures ($(date '+%Y-%m-%d %H:%M'))." \
    > "$LOGS/crashes/NONE.txt"
fi
say "crash files: $(ls "$LOGS/crashes" | wc -l | tr -d ' ')"
step_end

# ---------------------------------------------------------------- compress videos (720 px wide, H.264, 30 fps)
step_start "compress videos"
if command -v ffmpeg > /dev/null 2>&1; then
  for V in "$OUT"/video/*.mp4; do
    [ -s "$V" ] || continue
    T="${V%.mp4}.tmp.mp4"
    if ffmpeg -nostdin -loglevel error -y -i "$V" -vf "scale=720:-2,fps=30" -c:v libx264 -preset medium -crf 23 \
         -pix_fmt yuv420p -movflags +faststart -an "$T"; then
      say "$(basename "$V"): $(du -h "$V" | cut -f1) -> $(du -h "$T" | cut -f1)"
      mv -f "$T" "$V"
    else
      rm -f "$T"; say "ffmpeg failed on $(basename "$V"), original kept"
    fi
  done
else
  say "ffmpeg not found: videos kept as recorded by simctl"
fi
step_end

xcrun simctl shutdown "$UDID" > /dev/null 2>&1 || true
if want screens; then
  [ -n "$(ls "$OUT/screens/390"/*.png 2>/dev/null)" ] || fail "no 390 screenshots"
fi
say "All captures done in $(( $(date +%s) - START_ALL )) s, failures: $FAILS"
[ "$FAILS" -eq 0 ]
