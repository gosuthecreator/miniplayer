// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Miniplayer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Miniplayer", path: "Sources/Miniplayer")
    ],
    swiftLanguageModes: [.v5]
)
