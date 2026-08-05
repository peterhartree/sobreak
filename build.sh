#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="SoBreak"
BUILD_DIR="$SCRIPT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
DEFAULT_SIGNING_IDENTITY="SoBreak Local Code Signing"

# Parse flags
DEBUG_FLAG=""
for arg in "$@"; do
    case "$arg" in
        --debug) DEBUG_FLAG="-D DEBUG" ;;
    esac
done

echo "Building $APP_NAME..."
if [ -n "$DEBUG_FLAG" ]; then
    echo "  (debug mode — short timers)"
fi

# Clean and create bundle structure
if [ -d "$APP_BUNDLE" ]; then
    trash "$APP_BUNDLE"
fi
mkdir -p "$MACOS"

# Compile
swiftc \
    $DEBUG_FLAG \
    -parse-as-library \
    -O \
    -target "$(uname -m)-apple-macosx13.0" \
    -framework Cocoa \
    -framework SwiftUI \
    -framework Combine \
    -framework IOKit \
    -framework CoreBluetooth \
    -framework CoreWLAN \
    -framework CoreLocation \
    -framework CoreAudio \
    -o "$MACOS/$APP_NAME" \
    "$SCRIPT_DIR/Sources/WhoopExercise.swift" \
    "$SCRIPT_DIR/Sources/SoBreak.swift"

# Copy Info.plist
cp "$SCRIPT_DIR/Info.plist" "$CONTENTS/Info.plist"

# Copy resources (doge images)
RESOURCES="$CONTENTS/Resources"
mkdir -p "$RESOURCES"
cp -R "$SCRIPT_DIR/Resources/images" "$RESOURCES/"

# Sign only after the bundle is complete. A certificate-backed signature gives
# macOS a stable designated requirement, so privacy grants survive updates.
SIGNING_IDENTITY="${SOBREAK_SIGNING_IDENTITY:-$DEFAULT_SIGNING_IDENTITY}"
if ! security find-identity -v -p codesigning | grep -Fq "\"$SIGNING_IDENTITY\""; then
    if [ "${SOBREAK_REQUIRE_STABLE_SIGNING:-0}" = "1" ]; then
        echo "Error: code-signing identity '$SIGNING_IDENTITY' is unavailable." >&2
        echo "Run ./setup-signing-identity.sh before building a release." >&2
        exit 1
    fi
    echo "Warning: '$SIGNING_IDENTITY' is unavailable; using a version-specific ad-hoc signature." >&2
    echo "         Bluetooth permission may need to be granted again after code changes." >&2
    SIGNING_IDENTITY="-"
fi

codesign --force --sign "$SIGNING_IDENTITY" "$APP_BUNDLE"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "Built: $APP_BUNDLE"
echo ""
echo "To run:  open $APP_BUNDLE"
echo "To install: ./install.sh"
