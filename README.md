<p align="center"><img src="docs/icon.png" width="128" alt="Miniplayer icon"></p>

# Miniplayer

A small player for the Spotify app on your Mac. It shows the song that is playing in a panel you can put anywhere: above your windows, or down on the desktop like a widget.

<p align="center">
  <img src="docs/small.png" width="360" alt="Miniplayer in the small size: cover, song, progress and playback buttons in a row">
  &nbsp;&nbsp;
  <img src="docs/large.png" width="200" alt="Miniplayer in the large size: cover on top, with shuffle, repeat and a volume bar">
</p>

It talks to the Spotify app directly, so there is no login, no account and no API key. Free and open source. If you like it, you can [support it on Ko-fi](https://ko-fi.com/gosuthecreator).

## Download

1. Download **Miniplayer-x.y.z.dmg** from the [latest release](https://github.com/gosuthecreator/miniplayer/releases/latest).
2. Open it and drag Miniplayer to Applications.
3. Open Miniplayer from Applications.

Requires macOS 14 Sonoma or later and the [Spotify app for Mac](https://www.spotify.com/download/mac/). Runs on Apple Silicon and Intel.

### The first time you open it

Miniplayer is not signed by Apple yet, so macOS stops it the first time:

1. Open Miniplayer. macOS says it can't verify it. Click **Done**.
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. Next to "Miniplayer was blocked", click **Open Anyway** and confirm with your password.

You only do this once. If you prefer Terminal, this does the same:

```bash
xattr -dr com.apple.quarantine /Applications/Miniplayer.app
```

Then macOS asks whether Miniplayer may control Spotify. Click **OK**. If you declined, turn it back on in System Settings → Privacy & Security → Automation → Miniplayer → Spotify.

## Use

- **Move:** drag the panel by anything that isn't a button or the progress bar. It remembers where you put it.
- **Seek:** click or drag the progress bar.
- **Volume:** scroll over the panel, use the speaker button in the small size, or the volume bar in the large size.
- **Open Spotify:** click the cover.
- **Settings:** right-click the panel, or click the note in the menu bar:
  - Shuffle, Repeat, Copy Song Link
  - Size: Small or Large, with or without the artwork
  - Position: Above Other Windows, or On Desktop behind your windows
  - Lock Position, Hide When Spotify Is Closed, Open at Login

Miniplayer has no Dock icon. It lives in the menu bar.

## Privacy

Everything happens on your Mac. Miniplayer reads and controls Spotify with AppleScript, and downloads cover art from Spotify's image server. Once a day it asks GitHub whether a newer version is out, and shows "Update Available" in the menu if there is one. It collects nothing and sends nothing about you.

## Build from source

You need the Xcode command line tools (`xcode-select --install`).

```bash
./build.sh            # builds Miniplayer.app in this folder
./build.sh install    # builds it, copies it to /Applications and opens it
./release.sh          # makes the .dmg and .zip for a release in dist/
```

`swift scripts/make-icon.swift` draws the app icon. `scripts/screenshots.sh` saves pictures of both sizes in `docs/`, showing whatever Spotify is playing.

### How it works

- `SpotifyController.swift` reads and controls Spotify with AppleScript. It listens for Spotify's own notification when the song changes and also checks every two seconds. It never launches Spotify by itself.
- `Panel.swift` is the borderless panel. It never takes focus from the app you are working in.
- `PlayerView.swift` is the SwiftUI interface, and `Theme.swift` holds its colors and sizes.
- `UpdateChecker.swift` looks for new releases on GitHub.

## License

MIT. See [LICENSE](LICENSE).

Miniplayer is an independent project. It is not made by, endorsed by or affiliated with Spotify. Spotify is a trademark of Spotify AB.
