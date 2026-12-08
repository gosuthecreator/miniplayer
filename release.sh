#!/bin/zsh
# Makes the files for a GitHub release in dist/: a disk image and a zip.
#
#   ./release.sh
#
# Bump CFBundleShortVersionString (and CFBundleVersion) in Resources/Info.plist first.
#
# With an Apple Developer membership, set both of these to sign and notarize,
# so the app opens without a warning:
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE="miniplayer"   # made once with: xcrun notarytool store-credentials miniplayer
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
NAME="Miniplayer-$VERSION"
APP="Miniplayer.app"

./build.sh

rm -rf dist
mkdir -p dist/stage
cp -R "$APP" dist/stage/
ln -s /Applications dist/stage/Applications
hdiutil create -quiet -volname "Miniplayer" -srcfolder dist/stage -fs HFS+ -format UDZO "dist/$NAME.dmg"
rm -rf dist/stage

if [[ -n "${DEVELOPER_ID:-}" && -n "${NOTARY_PROFILE:-}" ]]; then
  codesign --force --timestamp --sign "$DEVELOPER_ID" "dist/$NAME.dmg"
  xcrun notarytool submit "dist/$NAME.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "dist/$NAME.dmg"
  xcrun stapler staple "$APP"
  NOTARIZED=yes
else
  NOTARIZED=no
fi

ditto -c -k --keepParent "$APP" "dist/$NAME.zip"

echo
echo "Release $VERSION (notarized: $NOTARIZED)"
(cd dist && shasum -a 256 *.dmg *.zip)
echo
echo "Upload both files to a new GitHub release tagged v$VERSION, for example:"
echo "  gh release create v$VERSION dist/$NAME.dmg dist/$NAME.zip --title \"Miniplayer $VERSION\" --notes-file CHANGELOG.md"
