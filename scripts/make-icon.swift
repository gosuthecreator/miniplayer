// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the project folder: swift scripts/make-icon.swift
import AppKit

let size: CGFloat = 1024

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

// Same colors as Theme.swift.
let paper = color(0.024, 0.020, 0.063)
let paper2 = color(0.071, 0.059, 0.110)
let ink = color(0.953, 0.941, 0.969)
let rule2 = color(0.239, 0.212, 0.298)
let brass = color(1.0, 0.651, 0.294)

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// The tile follows Apple's macOS icon grid: 824 points inside a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
paper.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGradient(starting: paper2, ending: paper)!.draw(in: shape, angle: -90)
ink.withAlphaComponent(0.09).setStroke()
let edge = NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
edge.lineWidth = 4
edge.stroke()

// Play symbol, nudged right so it looks centered.
let play = NSBezierPath()
play.move(to: NSPoint(x: 432, y: 432))
play.line(to: NSPoint(x: 432, y: 712))
play.line(to: NSPoint(x: 674, y: 572))
play.close()
play.lineJoinStyle = .round
play.lineWidth = 44
ink.set()
play.fill()
play.stroke()

// Progress line: the one brass element, as in the player.
let track = NSRect(x: 262, y: 286, width: 500, height: 22)
rule2.setFill()
NSBezierPath(roundedRect: track, xRadius: 11, yRadius: 11).fill()
brass.setFill()
NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: 300, height: track.height), xRadius: 11, yRadius: 11).fill()

NSGraphicsContext.restoreGraphicsState()

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
let master = iconset.appendingPathComponent("master.png")
try! rep.representation(using: .png, properties: [:])!.write(to: master)

func shell(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    try! p.run()
    p.waitUntilExit()
    precondition(p.terminationStatus == 0, "failed: \(args.joined(separator: " "))")
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        shell(["sips", "-z", "\(px)", "\(px)", master.path, "--out", iconset.appendingPathComponent(name).path])
    }
}
let preview = URL(fileURLWithPath: "docs/icon.png")
try? fm.createDirectory(at: preview.deletingLastPathComponent(), withIntermediateDirectories: true)
try? fm.removeItem(at: preview)
shell(["sips", "-z", "256", "256", master.path, "--out", preview.path])
try! fm.removeItem(at: master)
shell(["iconutil", "-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"])
print("Wrote Resources/AppIcon.icns")
