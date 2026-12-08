#!/bin/zsh
# Saves docs/small.png and docs/large.png from the built app, showing the song playing in Spotify now.
# Start a song you are happy to show in public first.
set -euo pipefail
cd "$(dirname "$0")/.."
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" Resources/Info.plist)
BEFORE=$(defaults read "$ID" layout 2>/dev/null || echo compact)
pkill -x Miniplayer 2>/dev/null || true
for layout in compact large; do
  defaults write "$ID" layout "$layout"
  name=$([[ $layout == compact ]] && echo small || echo large)
  open -n --env MINIPLAYER_SNAPSHOT="$PWD/docs/$name.png" Miniplayer.app
  sleep 5
  pkill -x Miniplayer || true
  sleep 1
done
defaults write "$ID" layout "$BEFORE"
echo "Saved docs/small.png and docs/large.png"
