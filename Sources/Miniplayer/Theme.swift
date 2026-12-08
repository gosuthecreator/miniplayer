import SwiftUI

// Direction: the Hallmark theme "Lumen" (night), carried over to a Mac surface.
// Violet-black ground, near-white ink, one brass signal (the progress bar).
enum Palette {
    static let paper  = Color(red: 0.024, green: 0.020, blue: 0.063)
    static let paper2 = Color(red: 0.071, green: 0.059, blue: 0.110)
    static let ink    = Color(red: 0.953, green: 0.941, blue: 0.969)
    static let ink2   = Color(red: 0.827, green: 0.800, blue: 0.851)
    static let muted  = Color(red: 0.627, green: 0.604, blue: 0.686)
    static let rule   = Color(red: 0.141, green: 0.122, blue: 0.196)
    static let rule2  = Color(red: 0.239, green: 0.212, blue: 0.298)
    static let brass  = Color(red: 1.000, green: 0.651, blue: 0.294)
}

enum Metrics {
    static let padding: CGFloat = 12
    static let artRadius: CGFloat = 8
    // Concentric: outer radius = inner radius + padding.
    static let windowRadius: CGFloat = artRadius + padding
}

enum Typeface {
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .serif) }
    static func body(_ size: CGFloat) -> Font { .system(size: size) }
    static func time() -> Font { .system(size: 11).monospacedDigit() }
}

enum Motion {
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var quick: Animation? { reduce ? nil : .easeOut(duration: 0.16) }
    static var fade: Animation? { reduce ? nil : .easeOut(duration: 0.28) }
}
