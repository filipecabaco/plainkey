#!/bin/sh
# Builds everything and runs the tests in Tests/. Takes another simulator's
# name if there is no iPhone 17: scripts/test.sh "iPhone 16"
set -e
cd "$(dirname "$0")/.."
name="${1:-iPhone 17}"
# By its id, as Xcode looks for a name only in the newest iOS.
id=$(xcrun simctl list devices available | grep -F "    $name (" | tail -1 | grep -oE '[0-9A-F-]{36}') || {
  echo "No simulator called $name. These exist:"
  xcrun simctl list devices available
  exit 1
}
xcodegen generate --quiet
xcodebuild test -quiet -project Plainkey.xcodeproj -scheme Plainkey \
  -destination "id=$id" -derivedDataPath build
echo "All tests passed."
