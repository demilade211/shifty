#!/bin/bash
# Runs the unit tests. Uses Xcode's tools without changing the system-wide setting.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift test
