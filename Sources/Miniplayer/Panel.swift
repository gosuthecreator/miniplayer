import AppKit
import SwiftUI

/// Borderless panel that never takes focus from the app you are working in.
final class MiniPanel: NSPanel {
    /// When true, dragging the panel does nothing.
    var isLocked = false

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 108),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func apply(_ placement: Placement) {
        switch placement {
        case .floating:
            level = .floating
        case .desktop:
            level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }
}

/// Lets the first click reach the buttons even though the panel is never active,
/// provides the right-click menu and turns scrolling into volume steps.
final class PanelHostingView<Content: View>: NSHostingView<Content> {
    var menuProvider: (() -> NSMenu)?
    /// Called with +1 or -1 for each volume step.
    var onVolumeStep: ((Int) -> Void)?
    private var scrollRemainder: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }

    override func scrollWheel(with event: NSEvent) {
        // Fingers up (or wheel up) means louder, whatever the scroll direction setting is.
        let direction: CGFloat = event.isDirectionInvertedFromDevice ? -1 : 1
        let delta = event.scrollingDeltaY * direction
        if event.hasPreciseScrollingDeltas {
            scrollRemainder += delta
            let steps = Int(scrollRemainder / 6)
            guard steps != 0 else { return }
            scrollRemainder -= CGFloat(steps) * 6
            onVolumeStep?(steps)
        } else if delta != 0 {
            onVolumeStep?(delta > 0 ? 3 : -3)
        }
    }
}

/// Background surface that moves the window when you drag it.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            guard let panel = window as? MiniPanel, !panel.isLocked else { return }
            panel.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}
}

/// Native blur of whatever is behind the window.
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
