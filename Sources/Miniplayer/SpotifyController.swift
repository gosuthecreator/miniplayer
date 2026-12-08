import AppKit
import Combine

struct Track: Equatable {
    var id: String
    var name: String
    var artist: String
    var album: String
    var artworkURL: URL?
    var duration: Double
    /// A shareable https link, or nil for local files.
    var webURL: URL?
}

enum PlayerStatus: Equatable {
    /// Waiting for Spotify's first answer (or for you to grant access).
    case connecting
    case notRunning
    case notAuthorized
    case stopped
    case playing
    case paused
}

/// Talks to the Spotify app through Apple Events. Never launches Spotify on its own:
/// every script checks first that Spotify is running.
final class SpotifyController: ObservableObject {
    static let bundleID = "com.spotify.client"

    @Published private(set) var status: PlayerStatus = .connecting
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage? {
        didSet { ambient = artwork.map(Self.ambientCopy) }
    }
    /// The cover shrunk to 6×6 points: stretched out, it becomes a calm tint behind the panel.
    @Published private(set) var ambient: NSImage?
    @Published private(set) var position: Double = 0
    @Published private(set) var positionDate = Date()
    @Published private(set) var shuffling = false
    @Published private(set) var repeating = false
    @Published private(set) var volume = 50
    /// Set while the volume is being changed, so the panel can show the level briefly.
    @Published private(set) var volumeChangedAt: Date?

    private let queue = DispatchQueue(label: "miniplayer.applescript")
    private var compiled: [String: NSAppleScript] = [:]   // only touched on `queue`
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Timer?
    private var ignorePollsUntil = Date.distantPast
    private var ignoreVolumeUntil = Date.distantPast
    private var stateRequestInFlight = false
    private var pendingVolume: DispatchWorkItem?
    private var artworkCache: [URL: NSImage] = [:]
    private var artworkTask: URLSessionDataTask?

    init() {
        let distributed = DistributedNotificationCenter.default()
        let token = distributed.addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        observers.append((distributed, token))

        let workspace = NSWorkspace.shared.notificationCenter
        let launched = workspace.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard Self.isSpotify(note) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.refresh() }
        }
        let terminated = workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard Self.isSpotify(note) else { return }
            self?.markNotRunning()
        }
        observers.append((workspace, launched))
        observers.append((workspace, terminated))

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    deinit {
        timer?.invalidate()
        for (center, token) in observers { center.removeObserver(token) }
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    /// The position right now, extrapolated locally between reads.
    func position(at date: Date) -> Double {
        guard status == .playing else { return position }
        let moved = position + date.timeIntervalSince(positionDate)
        return min(moved, track?.duration ?? moved)
    }

    // MARK: Commands

    func playPause() {
        guard isRunning else { return openSpotify() }
        if status == .playing {
            position = position(at: Date()); positionDate = Date(); status = .paused
        } else if status == .paused {
            positionDate = Date(); status = .playing
        }
        ignorePollsUntil = Date().addingTimeInterval(0.6)
        command("playpause")
    }

    func nextTrack() { command("next track") }

    func previousTrack() { command("previous track") }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, track?.duration ?? seconds))
        position = clamped
        positionDate = Date()
        ignorePollsUntil = Date().addingTimeInterval(1.2)
        command(String(format: "set player position to %.2f", locale: Locale(identifier: "en_US_POSIX"), clamped))
    }

    func toggleShuffle() {
        shuffling.toggle()
        ignorePollsUntil = Date().addingTimeInterval(0.8)
        command("set shuffling to \(shuffling)")
    }

    func toggleRepeat() {
        repeating.toggle()
        ignorePollsUntil = Date().addingTimeInterval(0.8)
        command("set repeating to \(repeating)")
    }

    /// Changes the volume at once in the panel and sends it to Spotify slightly debounced,
    /// so a fast scroll does not queue up dozens of Apple Events.
    func setVolume(_ value: Int) {
        guard isRunning, track != nil else { return }
        let clamped = max(0, min(100, value))
        volume = clamped
        volumeChangedAt = Date()
        ignoreVolumeUntil = Date().addingTimeInterval(1.5)
        pendingVolume?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.command("set sound volume to \(clamped)", refreshAfter: false) }
        pendingVolume = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
    }

    func copyLink() {
        guard let url = track?.webURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func openSpotify() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Reading

    func refresh() {
        guard isRunning else { return markNotRunning() }
        // Don't queue new questions while Spotify (or the permission prompt) hasn't answered yet.
        guard !stateRequestInFlight else { return }
        stateRequestInFlight = true
        run(Self.stateScript) { [weak self] result in
            self?.stateRequestInFlight = false
            self?.apply(result)
        }
    }

    private func command(_ body: String, refreshAfter: Bool = true) {
        guard isRunning else { return }
        let source = """
        if application "Spotify" is running then
            tell application "Spotify"
                with timeout of 3 seconds
                    \(body)
                end timeout
            end tell
        end if
        """
        run(source) { [weak self] _ in
            guard refreshAfter else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.refresh() }
        }
    }

    private static let stateScript = """
    if application "Spotify" is running then
        tell application "Spotify"
            with timeout of 3 seconds
                set s to player state as string
                if s is "stopped" then return {s}
                set t to current track
                return {s, id of t, name of t, artist of t, album of t, artwork url of t, duration of t, player position, spotify url of t, sound volume, shuffling, repeating}
            end timeout
        end tell
    else
        return {"notrunning"}
    end if
    """

    private enum ScriptResult {
        case success(NSAppleEventDescriptor)
        case failure(code: Int)
    }

    private func run(_ source: String, completion: @escaping (ScriptResult) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let script = self.compiled[source] ?? {
                let fresh = NSAppleScript(source: source)!
                // Volume and seek commands change with every value; only cache the fixed scripts.
                let varies = source.contains("set sound volume") || source.contains("set player position")
                if !varies { self.compiled[source] = fresh }
                return fresh
            }()
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            let result: ScriptResult
            if let error {
                result = .failure(code: (error[NSAppleScript.errorNumber] as? Int) ?? 0)
            } else {
                result = .success(output)
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func apply(_ result: ScriptResult) {
        switch result {
        case .failure(let code):
            // -1743: access not granted. -600: Spotify quit midway.
            if code == -1743 || code == -1744 {
                status = .notAuthorized
            } else if code == -600 || !isRunning {
                markNotRunning()
            }
        case .success(let list):
            guard Date() >= ignorePollsUntil else { return }
            let state = list.atIndex(1)?.stringValue ?? "stopped"
            switch state {
            case "notrunning":
                markNotRunning()
            case "playing", "paused":
                guard list.numberOfItems >= 12 else { return clearTrack(status: .stopped) }
                let rawDuration = list.atIndex(7)?.doubleValue ?? 0
                let next = Track(
                    id: list.atIndex(2)?.stringValue ?? "",
                    name: list.atIndex(3)?.stringValue ?? "",
                    artist: list.atIndex(4)?.stringValue ?? "",
                    album: list.atIndex(5)?.stringValue ?? "",
                    artworkURL: (list.atIndex(6)?.stringValue).flatMap { URL(string: $0) },
                    // Spotify reports duration in milliseconds, although its dictionary says seconds.
                    duration: rawDuration >= 1000 ? rawDuration / 1000 : rawDuration,
                    webURL: Self.webURL(from: list.atIndex(9)?.stringValue)
                )
                if next != track { track = next }
                position = list.atIndex(8)?.doubleValue ?? 0
                positionDate = Date()
                if Date() >= ignoreVolumeUntil {
                    let polled = Int(list.atIndex(10)?.int32Value ?? Int32(volume))
                    if polled != volume { volume = polled }
                }
                let polledShuffle = list.atIndex(11)?.booleanValue ?? false
                let polledRepeat = list.atIndex(12)?.booleanValue ?? false
                if polledShuffle != shuffling { shuffling = polledShuffle }
                if polledRepeat != repeating { repeating = polledRepeat }
                let nextStatus: PlayerStatus = state == "playing" ? .playing : .paused
                if status != nextStatus { status = nextStatus }
                loadArtwork(next.artworkURL)
            default:
                clearTrack(status: .stopped)
            }
        }
    }

    /// spotify:track:abc → https://open.spotify.com/track/abc. Local files have no link.
    private static func webURL(from uri: String?) -> URL? {
        guard let parts = uri?.split(separator: ":"), parts.count == 3,
              parts[0] == "spotify", parts[1] != "local" else { return nil }
        return URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])")
    }

    private func markNotRunning() {
        clearTrack(status: .notRunning)
    }

    private func clearTrack(status newStatus: PlayerStatus) {
        if status != newStatus { status = newStatus }
        if track != nil { track = nil }
        if artwork != nil { artwork = nil }
        position = 0
    }

    private func loadArtwork(_ url: URL?) {
        guard let url else { artwork = nil; return }
        if let cached = artworkCache[url] {
            if artwork !== cached { artwork = cached }
            return
        }
        if artworkTask?.originalRequest?.url == url { return }
        artworkTask?.cancel()
        let task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            let image = data.flatMap { NSImage(data: $0) }
            DispatchQueue.main.async {
                guard let self else { return }
                if self.artworkTask?.originalRequest?.url == url { self.artworkTask = nil }
                guard let image else { return }
                if self.artworkCache.count > 40 { self.artworkCache.removeAll() }
                self.artworkCache[url] = image
                if self.track?.artworkURL == url { self.artwork = image }
            }
        }
        artworkTask = task
        task.resume()
    }

    private static func ambientCopy(of image: NSImage) -> NSImage {
        let size = NSSize(width: 6, height: 6)
        let small = NSImage(size: size)
        small.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1)
        small.unlockFocus()
        return small
    }

    private static func isSpotify(_ note: Notification) -> Bool {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        return app?.bundleIdentifier == bundleID
    }
}
