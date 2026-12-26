#!/bin/bash
# Builds Shifty.app into apps/mac/build. Usage: scripts/build-app.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
configuration="${1:-release}"
swift build -c "$configuration" --product Shifty
app="build/Shifty.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c "$configuration" --show-bin-path)/Shifty" "$app/Contents/MacOS/Shifty"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp THIRD_PARTY_NOTICES.md Resources/AppIcon.icns "$app/Contents/Resources/"
# There is no signing certificate yet. This fixed requirement lets macOS recognise a rebuilt app, so
# permissions are not lost on every build. Replace it with a Developer ID before sharing the app.
codesign --force --sign - --identifier com.shifty.mac -r='designated => identifier "com.shifty.mac"' "$app"
echo "Built $(pwd)/$app"
