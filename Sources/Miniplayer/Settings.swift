import AppKit
import Combine
import ServiceManagement

enum PlayerLayout: String, CaseIterable {
    case compact, large
}

enum Placement: String, CaseIterable {
    /// Floats above all other windows.
    case floating
    /// Sits on the desktop, behind your windows, like a widget.
    case desktop
}

final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var layout: PlayerLayout {
        didSet { defaults.set(layout.rawValue, forKey: "layout") }
    }

    @Published var placement: Placement {
        didSet { defaults.set(placement.rawValue, forKey: "placement") }
    }

    /// Stops the panel from moving when you drag it.
    @Published var locked: Bool {
        didSet { defaults.set(locked, forKey: "locked") }
    }

    /// Hides the panel while Spotify is closed and brings it back when Spotify opens.
    @Published var hidesWhenSpotifyCloses: Bool {
        didSet { defaults.set(hidesWhenSpotifyCloses, forKey: "hidesWhenSpotifyCloses") }
    }

    /// Shows the cover, and the faint tint taken from it. Off leaves only text and controls.
    @Published var showsArtwork: Bool {
        didSet { defaults.set(!showsArtwork, forKey: "hidesArtwork") }
    }

    init() {
        layout = PlayerLayout(rawValue: defaults.string(forKey: "layout") ?? "") ?? .compact
        placement = Placement(rawValue: defaults.string(forKey: "placement") ?? "") ?? .floating
        locked = defaults.bool(forKey: "locked")
        hidesWhenSpotifyCloses = defaults.bool(forKey: "hidesWhenSpotifyCloses")
        showsArtwork = !defaults.bool(forKey: "hidesArtwork")
    }

    var savedOrigin: CGPoint? {
        get {
            guard let text = defaults.string(forKey: "origin") else { return nil }
            let point = NSPointFromString(text)
            return point == .zero ? nil : point
        }
        set {
            if let newValue { defaults.set(NSStringFromPoint(newValue), forKey: "origin") }
        }
    }

    var opensAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Miniplayer: could not change Open at Login: \(error.localizedDescription)")
        }
        objectWillChange.send()
    }
}
