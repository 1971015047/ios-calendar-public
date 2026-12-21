#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="$(xcrun simctl list devices available -j | python3 Scripts/select_simulator.py "${1:-iPhone 16 Pro}")"
APP="build/Build/Products/Debug-iphonesimulator/MIUICalendar.app"
if [ ! -d "$APP" ]; then
  echo "Run Scripts/test.sh first to build the Debug simulator app." >&2
  exit 1
fi
xcrun simctl bootstatus "$DEVICE" -b
mkdir -p build/screenshots
if [ "${GITHUB_ACTIONS:-}" = true ]; then
  DATA="$(xcrun simctl get_app_container "$DEVICE" com.coldcoffee.miuicalendar data)"
  mkdir -p build/screenshots/widgets
  cp "$DATA"/Documents/CardPreviews/*.png build/screenshots/widgets/
  test "$(find build/screenshots/widgets -name '*.png' | wc -l)" -eq 20
  for name in CalendarGridV2 CalendarDateV2D16W6 CalendarDateV2D19W7 CalendarDateV2D20W1 CalendarDateV2D01W6; do
    dir="MIUICalendar/Resources/DateIcons.xcassets/$name.appiconset"
    cp "$dir/icon.png" "build/screenshots/$name.png"
    for appearance in dark tinted; do
      cp "$dir/$appearance.png" "build/screenshots/$name-$appearance.png"
    done
  done
fi
xcrun simctl install "$DEVICE" "$APP"
capture() {
  local mode="$1" file="$2" result pid
  result="$(SIMCTL_CHILD_CALENDAR_PREVIEW_MODE="$mode" xcrun simctl launch --terminate-running-process "$DEVICE" com.coldcoffee.miuicalendar)"
  echo "$result"
  pid="${result##* }"
  sleep 4
  kill -0 "$pid"
  xcrun simctl io "$DEVICE" screenshot "build/screenshots/$file.png"
  test -s "build/screenshots/$file.png"
}

for mode in year month week day; do
  capture "$mode" "$mode"
done

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  xcrun simctl ui "$DEVICE" appearance dark
  for mode in year month week day; do
    capture "$mode" "$mode-dark"
  done
  xcrun simctl ui "$DEVICE" appearance light
  # Measure the same three switches without XCUITest polling the accessibility
  # hierarchy or a recorder running. Keep these separate from the tap traces.
  SIMCTL_CHILD_CALENDAR_FRAME_PROBE=solo SIMCTL_CHILD_CALENDAR_PREVIEW_MODE=month \
    xcrun simctl launch --terminate-running-process "$DEVICE" com.coldcoffee.miuicalendar
  sleep 11
  data="$(xcrun simctl get_app_container "$DEVICE" com.coldcoffee.miuicalendar data)"
  mkdir -p build/screenshots/interaction
  for trace in "$data"/tmp/solo-month-to-year-*.json; do
    if [ -s "$trace" ]; then cp "$trace" build/screenshots/interaction/; fi
  done
  sleep 1
  SIMCTL_CHILD_CALENDAR_MOTION_DEMO=1 SIMCTL_CHILD_CALENDAR_PREVIEW_MODE=year xcrun simctl launch --terminate-running-process "$DEVICE" com.coldcoffee.miuicalendar
  xcrun simctl io "$DEVICE" recordVideo --codec=h264 --force build/screenshots/motion.mp4 &
  recording=$!
  sleep 18
  kill -INT "$recording" 2>/dev/null || true
  wait "$recording" || echo "Video recording unavailable"
  if [[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ]]; then
    xcrun simctl install "$DEVICE" "$APP"
  fi
  xcrun simctl ui "$DEVICE" appearance light
  SIMCTL_CHILD_CALENDAR_VERIFY_ICON=1 xcrun simctl launch --terminate-running-process "$DEVICE" com.coldcoffee.miuicalendar -settings.updateIcon YES
  sleep 7
  DATA="$(xcrun simctl get_app_container "$DEVICE" com.coldcoffee.miuicalendar data)"
  if [ -f "$DATA/tmp/calendar-icon-result.txt" ]; then
    cat "$DATA/tmp/calendar-icon-result.txt"
    echo
  fi
  xcrun simctl io "$DEVICE" screenshot build/screenshots/icon-request.png
  xcrun simctl terminate "$DEVICE" com.coldcoffee.miuicalendar
  sleep 2
  xcrun simctl io "$DEVICE" screenshot build/screenshots/icon-home.png
  xcrun simctl ui "$DEVICE" appearance dark
  sleep 2
  xcrun simctl io "$DEVICE" screenshot build/screenshots/icon-home-dark.png
  xcrun simctl ui "$DEVICE" appearance light
fi

# Probe real gestures and the simulator's independent SpringBoard appearance.
# Keep the result bundle summary and screenshots even on iOS versions without
# the Home Screen editor. Only run on an ephemeral GitHub-hosted machine.
if [[ "${GITHUB_ACTIONS:-}" = true && "${RUNNER_ENVIRONMENT:-}" = github-hosted ]]; then
  result="$PWD/build/interaction.xcresult"
  report="$PWD/build/screenshots/interaction"
  mkdir -p "$report"
  ui_status=0
  # Record only the actual XCTest drag. App containers may move on reinstall.
  (
    for ((attempt=0;attempt<150;attempt++)); do
      data="$(xcrun simctl get_app_container "$DEVICE" com.coldcoffee.miuicalendar data 2>/dev/null || true)"
      if [[ -n "$data" && -f "$data/tmp/calendar-tabs-ready" ]]; then
        xcrun simctl io "$DEVICE" recordVideo --codec=h264 --force "$report/drag.mp4" &
        pid=$!
        # XCUITest can take a minute to resolve the first set of elements.
        # Record through the end of the drag test, including slow CI runners.
        for ((tick=0;tick<115;tick++)); do
          if grep -Eq "testGlassTabTracking.*(passed|failed)|testMonthGestures.*started" build/interaction.log 2>/dev/null; then break; fi
          [[ -f "$report/status.txt" ]] && break
          sleep 1
        done
        kill -INT "$pid" 2>/dev/null || true
        wait "$pid" || true
        break
      fi
      [[ -f "$report/status.txt" ]] && break
      sleep 1
    done
  ) &
  recording=$!
  TEST_RUNNER_CALENDAR_DISPOSABLE_SIMULATOR=YES xcodebuild test \
    -parallel-testing-enabled NO -project MIUICalendar.xcodeproj \
    -scheme CalendarGestures -configuration Debug \
    -destination "platform=iOS Simulator,id=$DEVICE" -derivedDataPath build \
    -resultBundlePath "$result" > build/interaction.log 2>&1 || ui_status=$?
  echo "UI probe exit status: $ui_status"
  grep -E "error:|Test Case|skipped|TEST (SUCCEEDED|FAILED)|Native tabs" build/interaction.log | tail -35 || true
  echo "$ui_status" > "$report/status.txt"
  wait "$recording" || true
  data="$(xcrun simctl get_app_container "$DEVICE" com.coldcoffee.miuicalendar data)"
  for trace in "$data"/tmp/month-to-year-*.json "$data/tmp/reminder-probe.json" "$data/tmp/reminder-foreground.txt"; do
    if [ -s "$trace" ]; then cp "$trace" "$report/"; fi
  done
  if [ -f "$report/reminder-probe.json" ]; then cat "$report/reminder-probe.json"; echo; fi
  if [ -f "$report/reminder-foreground.txt" ]; then cat "$report/reminder-foreground.txt"; echo; fi
  tail -480 build/interaction.log > "$report/test.log"
  xcrun xcresulttool get test-results summary --path "$result" > "$report/summary.json" || true
  xcrun xcresulttool export attachments --path "$result" --output-path "$PWD/build/ui-shots" || true
  python3 - "$PWD/build/ui-shots" "$report" <<'PY'
from pathlib import Path
import json, sys, shutil
folder, out = map(Path, sys.argv[1:])
manifest = folder / 'manifest.json'
if manifest.is_file():
    shutil.copy2(manifest, out)
    for test in json.loads(manifest.read_text()):
        for shot in test.get('attachments',[]):
            name = shot.get('suggestedHumanReadableName','')
            src = folder / shot['exportedFileName']
            if src.suffix.lower() in ('.jpeg','.jpg','.png') and not name.lower().startswith('screenshot'):
                label = Path(name).stem.split('_0_')[0]
                shutil.copyfile(src, out / (label + src.suffix))
PY
fi
