#!/bin/bash
# Runs the unit tests. They need the full Xcode app (for XCTest), not just the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/developer-tools.sh xcode
swift test
