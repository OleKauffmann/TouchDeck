// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TouchDeck",
    defaultLocalization: "de",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "TouchDeck"),
        .testTarget(name: "TouchDeckTests", dependencies: ["TouchDeck"]),
    ]
)
