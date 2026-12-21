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

echo "==> Running unit tests on: $DEVICE"
xcodebuild test \
  -parallel-testing-enabled NO \
  -project MIUICalendar.xcodeproj \
  -scheme MIUICalendar \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath build || {
    status=$?
    if [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
      # Only export crash reports for this app from the disposable simulator.
      mkdir -p build/screenshots/diagnostics
      result="$(find build/Logs/Test -name '*.xcresult' -maxdepth 1 -print -quit)"
      if [[ -n "$result" ]]; then
        xcrun xcresulttool export diagnostics --path "$result" --output-path build/test-diagnostics || true
      fi
      find "$HOME/Library/Logs/DiagnosticReports" build/test-diagnostics \
        "$HOME/Library/Developer/CoreSimulator/Devices/$DEVICE/data/Library/Logs" \
        -type f \( -name '*MIUICalendar*.ips' -o -name '*MIUICalendar*.crash' \) \
        -exec cp {} build/screenshots/diagnostics/ \; 2>/dev/null || true
      xcrun simctl io "$DEVICE" screenshot build/screenshots/diagnostics/launch.png || true
    fi
    exit "$status"
  }
