#!/bin/zsh
# Builds Miniplayer.app for both Apple Silicon and Intel Macs.
#
#   ./build.sh           builds Miniplayer.app in this folder
#   ./build.sh install   also copies it to /Applications and opens it
#
# Signing: without DEVELOPER_ID the app is signed ad hoc, which is enough to run it on this Mac.
# With DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" it is signed for distribution.
set -euo pipefail
cd "$(dirname "$0")"

ARCHS=(--arch arm64 --arch x86_64)
swift build -c release $ARCHS
BIN="$(swift build -c release $ARCHS --show-bin-path)/Miniplayer"

APP="Miniplayer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Miniplayer"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --force --options runtime --timestamp \
    --entitlements Resources/Miniplayer.entitlements --sign "$DEVELOPER_ID" "$APP"
else
  codesign --force --sign - "$APP"
fi
echo "Built: $PWD/$APP ($(lipo -archs "$APP/Contents/MacOS/Miniplayer"))"

if [[ "${1:-}" == "install" ]]; then
  pkill -x Miniplayer 2>/dev/null || true
  rm -rf "/Applications/$APP"
  cp -R "$APP" /Applications/
  open "/Applications/$APP"
  echo "Installed in /Applications and opened."
fi
