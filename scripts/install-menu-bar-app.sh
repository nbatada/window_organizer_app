#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="WindowOrganizerApp"
BUILD_PATH="$ROOT_DIR/.build/arm64-apple-macosx/debug/$APP_NAME"
APP_BUNDLE="${1:-$HOME/Applications/$APP_NAME.app}"

cd "$ROOT_DIR"

swift build --disable-sandbox

mkdir -p "$(dirname "$APP_BUNDLE")"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
cp "$ROOT_DIR/Support/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$BUILD_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null

if open "$APP_BUNDLE"; then
    echo "Installed and launched: $APP_BUNDLE"
else
    echo "Installed: $APP_BUNDLE"
    echo "Launch it from Finder or run: open \"$APP_BUNDLE\""
fi
