#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
bash Scripts/prepare_icons.sh

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild not found. This script must run on macOS with Xcode 26 or newer." >&2
  exit 1
fi

DEVICE="$(xcrun simctl list devices available -j | python3 Scripts/select_simulator.py "${1:-iPhone 16 Pro}")"

echo "==> Using simulator: $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
if [ -z "${CI:-}" ]; then open -a Simulator; fi
xcrun simctl bootstatus "$DEVICE" -b

echo "==> Building for simulator"
xcodebuild \
  -project MIUICalendar.xcodeproj \
  -scheme MIUICalendar \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath build \
  build

APP="build/Build/Products/Debug-iphonesimulator/MIUICalendar.app"
if [ ! -d "$APP" ]; then
  echo "App bundle not found at $APP" >&2
  exit 1
fi

echo "==> Installing and launching"
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl launch "$DEVICE" com.coldcoffee.miuicalendar

echo "Done. If the simulator is already showing another app, press the Home indicator and open 日历."
