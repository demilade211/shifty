#!/bin/bash
# Finds Apple's developer tools for the other scripts, without changing the system-wide setting.
# Sourced, not run. Pass "xcode" to require full Xcode (the unit tests need it for XCTest).
# Order: $DEVELOPER_DIR if set, then any Xcode in /Applications, then whatever xcode-select points at.

need="${1:-any}"

fail() {
    echo "" >&2
    echo "Shifty: $1" >&2
    echo "" >&2
    echo "$2" >&2
    echo "" >&2
    exit 1
}

if [ -n "${DEVELOPER_DIR:-}" ] && [ ! -d "$DEVELOPER_DIR" ]; then
    fail "DEVELOPER_DIR is set to $DEVELOPER_DIR, which does not exist." \
         "Unset it (run: unset DEVELOPER_DIR) or point it at an existing Xcode, then try again."
fi

if [ -z "${DEVELOPER_DIR:-}" ]; then
    for app in /Applications/Xcode.app /Applications/Xcode*.app; do
        if [ -d "$app/Contents/Developer" ]; then DEVELOPER_DIR="$app/Contents/Developer"; break; fi
    done
fi

if [ -z "${DEVELOPER_DIR:-}" ]; then
    selected="$(xcode-select -p 2>/dev/null || true)"
    if [ -n "$selected" ] && [ -d "$selected" ]; then DEVELOPER_DIR="$selected"; fi
fi

# xcode-select can still point at an Xcode that was deleted; the Command Line Tools may be there anyway.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Library/Developer/CommandLineTools/usr/bin ]; then
    DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi

if [ -z "${DEVELOPER_DIR:-}" ]; then
    fail "Apple's developer tools are not installed." \
         "Install them with:  xcode-select --install
Wait for the installer to finish, then run this script again."
fi
export DEVELOPER_DIR

if [ "$need" = "xcode" ] && [[ "$DEVELOPER_DIR" == *CommandLineTools* ]]; then
    fail "the unit tests need the full Xcode app; only the Command Line Tools are installed." \
         "Install Xcode from the App Store and open it once, or skip the tests: building the app needs only the Command Line Tools."
fi

if ! version="$(xcrun swift --version 2>/dev/null)"; then
    fail "Swift could not run from $DEVELOPER_DIR." \
         "If you just installed Xcode, open it once and accept the licence, or run:  sudo xcodebuild -license accept
If the Command Line Tools are broken, reinstall them:  sudo rm -rf /Library/Developer/CommandLineTools && xcode-select --install"
fi

major="$(echo "$version" | sed -n 's/.*Swift version \([0-9]*\).*/\1/p' | head -1)"
if [ -n "$major" ] && [ "$major" -lt 6 ]; then
    fail "Shifty needs Swift 6 or later; $DEVELOPER_DIR has Swift $major." \
         "Update Xcode or the Command Line Tools in System Settings > General > Software Update, then try again."
fi
