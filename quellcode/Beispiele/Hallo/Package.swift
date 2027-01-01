// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Hallo",
    platforms: [.macOS(.v15)],
    products: [.library(name: "HalloPlugin", type: .dynamic, targets: ["HalloPlugin"])],
    dependencies: [.package(path: "../../Kit")],
    targets: [.target(name: "HalloPlugin", dependencies: [.product(name: "TouchDeckKit", package: "Kit")])]
)
