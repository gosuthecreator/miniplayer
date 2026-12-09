import AppKit
import Combine
import SwiftUI

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let spotify = SpotifyController()
    private let settings = Settings()
    private let panel = MiniPanel()
    private let updates = UpdateChecker()
    private var hosting: PanelHostingView<PlayerView>!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()
    /// True when you hid the panel yourself; then it stays hidden when Spotify opens.
    private var hiddenByUser = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        hosting = PanelHostingView(rootView: PlayerView(spotify: spotify, settings: settings))
        hosting.menuProvider = { [unowned self] in self.makeMenu() }
        hosting.onVolumeStep = { [unowned self] steps in spotify.setVolume(spotify.volume + steps) }
        panel.contentView = hosting
        panel.apply(settings.placement)
        panel.isLocked = settings.locked
        resizeToFit(keepingTopLeft: false)
        placeInitially()
        updateVisibility()

        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [unowned self] _ in
            settings.savedOrigin = panel.frame.origin
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [unowned self] _ in
            keepOnScreen()
        }

        settings.$layout.dropFirst().sink { [unowned self] _ in
            DispatchQueue.main.async { self.resizeToFit(keepingTopLeft: true) }
        }.store(in: &cancellables)
        settings.$showsArtwork.dropFirst().sink { [unowned self] _ in
            DispatchQueue.main.async { self.resizeToFit(keepingTopLeft: true) }
        }.store(in: &cancellables)
        settings.$placement.dropFirst().sink { [unowned self] placement in
            panel.apply(placement)
        }.store(in: &cancellables)
        settings.$locked.sink { [unowned self] locked in
            panel.isLocked = locked
        }.store(in: &cancellables)
        settings.$hidesWhenSpotifyCloses.dropFirst().sink { [unowned self] _ in
            DispatchQueue.main.async { self.updateVisibility() }
        }.store(in: &cancellables)
        spotify.$status.removeDuplicates().dropFirst().sink { [unowned self] _ in
            DispatchQueue.main.async { self.updateVisibility() }
        }.store(in: &cancellables)
        // The shadow follows the rounded shape; redraw it when the content changes.
        spotify.objectWillChange.receive(on: RunLoop.main).sink { [unowned self] _ in
            DispatchQueue.main.async { self.panel.invalidateShadow() }
        }.store(in: &cancellables)

        // Test hook: MINIPLAYER_SNAPSHOT=/path/image.png saves a picture of the panel after three seconds.
        if let path = ProcessInfo.processInfo.environment["MINIPLAYER_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [unowned self] in snapshot(to: path) }
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Miniplayer")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        updates.start()
    }

    private func snapshot(to path: String) {
        let bounds = hosting.bounds
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        hosting.cacheDisplay(in: bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Opening the app again while it runs brings the panel back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        hiddenByUser = false
        panel.orderFrontRegardless()
        return false
    }

    // MARK: Visibility

    private func updateVisibility() {
        let spotifyClosed = spotify.status == .notRunning
        let shouldShow = !hiddenByUser && !(settings.hidesWhenSpotifyCloses && spotifyClosed)
        if shouldShow, !panel.isVisible {
            panel.orderFrontRegardless()
        } else if !shouldShow, panel.isVisible {
            panel.orderOut(nil)
        }
    }

    // MARK: Placement

    private func resizeToFit(keepingTopLeft: Bool) {
        let size = hosting.fittingSize
        let old = panel.frame
        var frame = NSRect(origin: old.origin, size: size)
        if keepingTopLeft { frame.origin.y = old.maxY - size.height }
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
        keepOnScreen()
    }

    private func placeInitially() {
        if let origin = settings.savedOrigin {
            panel.setFrameOrigin(origin)
            keepOnScreen()
        } else if let visible = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 24,
                                         y: visible.maxY - panel.frame.height - 24))
        }
    }

    /// Moves the panel back on screen if a display was disconnected.
    private func keepOnScreen() {
        let frame = panel.frame
        let screens = NSScreen.screens
        if screens.contains(where: { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 40)) }) { return }
        guard let visible = (NSScreen.main ?? screens.first)?.visibleFrame else { return }
        let x = min(max(frame.minX, visible.minX + 12), visible.maxX - frame.width - 12)
        let y = min(max(frame.minY, visible.minY + 12), visible.maxY - frame.height - 12)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: Menu (menu bar and right-click)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in makeMenu().items {
            item.menu?.removeItem(item)
            menu.addItem(item)
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let hasTrack = spotify.track != nil

        menu.addItem(item(panel.isVisible ? "Hide Miniplayer" : "Show Miniplayer", #selector(toggleVisible)))
        menu.addItem(.separator())

        menu.addItem(item("Shuffle", #selector(toggleShuffle), checked: spotify.shuffling, enabled: hasTrack))
        menu.addItem(item("Repeat", #selector(toggleRepeat), checked: spotify.repeating, enabled: hasTrack))
        menu.addItem(item("Copy Song Link", #selector(copyLink), enabled: spotify.track?.webURL != nil))
        menu.addItem(.separator())

        menu.addItem(header("Size"))
        menu.addItem(item("Small", #selector(setCompact), checked: settings.layout == .compact))
        menu.addItem(item("Large", #selector(setLarge), checked: settings.layout == .large))
        menu.addItem(item("Show Artwork", #selector(toggleArtwork), checked: settings.showsArtwork))
        menu.addItem(.separator())

        menu.addItem(header("Position"))
        menu.addItem(item("Above Other Windows", #selector(setFloating), checked: settings.placement == .floating))
        menu.addItem(item("On Desktop", #selector(setDesktop), checked: settings.placement == .desktop))
        menu.addItem(item("Lock Position", #selector(toggleLock), checked: settings.locked))
        menu.addItem(item("Hide When Spotify Is Closed", #selector(toggleHideWhenClosed), checked: settings.hidesWhenSpotifyCloses))
        menu.addItem(.separator())

        menu.addItem(item("Open at Login", #selector(toggleLogin), checked: settings.opensAtLogin))
        menu.addItem(item("Open Spotify", #selector(openSpotify)))
        menu.addItem(.separator())

        if let release = updates.available {
            menu.addItem(item("Update Available: \(release.version)…", #selector(openUpdate)))
        }
        menu.addItem(item("About Miniplayer", #selector(showAbout)))
        if supportURL != nil {
            menu.addItem(item("Support Miniplayer…", #selector(openSupport)))
        }
        menu.addItem(item("Quit Miniplayer", #selector(quit), key: "q"))
        return menu
    }

    private func header(_ title: String) -> NSMenuItem {
        NSMenuItem.sectionHeader(title: title)
    }

    private func item(_ title: String, _ action: Selector, checked: Bool = false, enabled: Bool = true, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: key)
        item.target = self
        item.state = checked ? .on : .off
        item.isEnabled = enabled
        return item
    }

    @objc private func toggleVisible() {
        if panel.isVisible {
            hiddenByUser = true
            panel.orderOut(nil)
        } else {
            hiddenByUser = false
            panel.orderFrontRegardless()
        }
    }

    @objc private func toggleShuffle() { spotify.toggleShuffle() }
    @objc private func toggleRepeat() { spotify.toggleRepeat() }
    @objc private func copyLink() { spotify.copyLink() }
    @objc private func setCompact() { settings.layout = .compact }
    @objc private func setLarge() { settings.layout = .large }
    @objc private func toggleArtwork() { settings.showsArtwork.toggle() }
    @objc private func setFloating() { settings.placement = .floating; panel.orderFrontRegardless() }
    @objc private func setDesktop() { settings.placement = .desktop }
    @objc private func toggleLock() { settings.locked.toggle() }
    @objc private func toggleHideWhenClosed() { settings.hidesWhenSpotifyCloses.toggle() }
    @objc private func toggleLogin() { settings.setOpensAtLogin(!settings.opensAtLogin) }
    @objc private func openSpotify() { spotify.openSpotify() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openUpdate() {
        if let url = updates.available?.url { NSWorkspace.shared.open(url) }
    }

    @objc private func openSupport() {
        if let url = supportURL { NSWorkspace.shared.open(url) }
    }

    /// A donation page (Ko-fi, Buy Me a Coffee) from Info.plist. The menu item is hidden while it is empty.
    private var supportURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "MPSupportURL") as? String)
            .flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    @objc private func showAbout() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
        if let url = UpdateChecker.repositoryURL {
            let credits = NSMutableAttributedString(string: "Works with the Spotify app on your Mac.\n")
            credits.append(NSAttributedString(string: url.absoluteString.replacingOccurrences(of: "https://", with: ""),
                                              attributes: [.link: url]))
            credits.addAttribute(.font, value: NSFont.systemFont(ofSize: 11), range: NSRange(location: 0, length: credits.length))
            options[.credits] = credits
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: options)
    }
}
