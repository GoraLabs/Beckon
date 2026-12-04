#!/bin/sh
# Generates the Xcode project, builds the app and runs the tests.
# Every change must pass this script.
set -eu

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is not installed. Install it with: brew install xcodegen" >&2
  exit 1
fi

xcodegen generate --quiet

DERIVED_DATA="build/DerivedData"

xcodebuild \
  -project Beckon.xcodeproj \
  -scheme Beckon \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  -quiet \
  build test

echo "check.sh: build and tests passed"
