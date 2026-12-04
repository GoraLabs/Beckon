#!/bin/sh
# Builds Beckon in the Release configuration and zips the app for download.
#
#   scripts/release.sh
#
# Writes build/release/Beckon-<version>.zip. The app is ad hoc signed unless
# Config/Signing.local.xcconfig says otherwise; it is not notarized (see
# docs/decisions.md). Do not commit the zip.
set -eu

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is not installed. Install it with: brew install xcodegen" >&2
  exit 1
fi

xcodegen generate --quiet

DERIVED_DATA="build/ReleaseDerivedData"
OUT="build/release"
APP="$DERIVED_DATA/Build/Products/Release/Beckon.app"

rm -rf "$DERIVED_DATA" "$OUT"

xcodebuild \
  -project Beckon.xcodeproj \
  -scheme Beckon \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  -quiet \
  build

# The whole bundle, including the embedded framework, must carry a valid
# signature, or Gatekeeper reports the download as damaged.
codesign --verify --deep --strict "$APP"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
mkdir -p "$OUT"
ZIP="$OUT/Beckon-$VERSION.zip"

# ditto keeps the framework's symlinks. Extended attributes stay out, so the
# zip has no __MACOSX folder and nothing from this Mac.
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$APP" "$ZIP"

echo "release.sh: $ZIP"
shasum -a 256 "$ZIP"
