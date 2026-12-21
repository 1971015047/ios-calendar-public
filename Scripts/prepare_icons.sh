#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
catalog="$PWD/MIUICalendar/Resources/DateIcons.xcassets"
stamp="$catalog/CalendarDateV2D31W7.appiconset/tinted.png"
if [[ ! -s "$stamp" || Scripts/GenerateIcons.swift -nt "$stamp" ]]; then
    unset SDKROOT
    xcrun --sdk macosx swift Scripts/GenerateIcons.swift "$catalog"
fi
