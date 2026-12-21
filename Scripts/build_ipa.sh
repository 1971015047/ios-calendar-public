#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
bash Scripts/prepare_icons.sh

PROJECT="MIUICalendar.xcodeproj"
SCHEME="MIUICalendar"
BUILD_DIR="$ROOT/build/unsigned"
IPA_DIR="$ROOT/IPA"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild not found. This script must run on macOS with Xcode 26 or newer." >&2
  exit 1
fi

VERSION="${VERSION:-$(grep -m1 'MARKETING_VERSION = ' "$PROJECT/project.pbxproj" \
  | sed -E 's/.*MARKETING_VERSION = "?([^";]+)"?;.*/\1/')}"
VERSION="${VERSION:-1.0.0}"

echo "==> Building unsigned arm64 app (version $VERSION)"
mkdir -p "$BUILD_DIR"

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build

APP="$BUILD_DIR/Build/Products/Release-iphoneos/MIUICalendar.app"
if [ ! -d "$APP" ]; then
  echo "Build succeeded but app bundle was not found at: $APP" >&2
  exit 1
fi

echo "==> Checking binary architecture"
ARCHS="$(lipo -archs "$APP/MIUICalendar")"
echo "    $ARCHS"
case "$ARCHS" in
  *arm64*) ;;
  *) echo "Expected arm64 slice, got: $ARCHS" >&2; exit 1 ;;
esac

echo "==> Checking bundle metadata"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist"

if [ "${GITHUB_ACTIONS:-}" = true ] && xcrun assetutil --info "$APP/Assets.car" > "$BUILD_DIR/assets.json"; then
  python3 - "$BUILD_DIR/assets.json" <<'PY'
import json, sys
from pathlib import Path
items = json.load(open(sys.argv[1]))
icons = [a for a in items if str(a.get("Name","")).startswith(("CalendarGrid","CalendarDate","CalendarBase","Today","CalendarPreview"))]
Path("build/screenshots/icon-catalog.json").write_text(json.dumps(icons, ensure_ascii=False, indent=1))
print("Compiled icon records:", len(icons))
PY
fi

echo "==> Packaging Payload"
STAGE="$(mktemp -d "$BUILD_DIR/stage.XXXXXX")"
mkdir -p "$STAGE/Payload" "$IPA_DIR"
ditto "$APP" "$STAGE/Payload/MIUICalendar.app"

OUT="$IPA_DIR/MIUICalendar-${VERSION}-unsigned.ipa"
ditto -c -k --norsrc --keepParent "$STAGE/Payload" "$STAGE/package.ipa"

echo "==> Verifying IPA structure"
python3 Scripts/check_ipa.py "$STAGE/package.ipa" "$VERSION"
mv "$STAGE/package.ipa" "$OUT"

echo "==> IPA ready (unsigned; sign with your own certificate)"
ls -lh "$OUT"
shasum -a 256 "$OUT"
echo "$OUT"
