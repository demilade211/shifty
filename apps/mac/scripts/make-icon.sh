#!/bin/bash
# Draws the app icon with the app's own face code and writes Resources/AppIcon.icns. Run after changing the icon.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release --product Shifty
set_dir="$(mktemp -d)/AppIcon.iconset"
"$(swift build -c release --show-bin-path)/Shifty" "--write-icon-set=$set_dir"
iconutil -c icns "$set_dir" -o Resources/AppIcon.icns
rm -rf "$(dirname "$set_dir")"
echo "Wrote $(pwd)/Resources/AppIcon.icns"
