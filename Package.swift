// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Lampdown",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Lampdown", path: "Sources/Lampdown"),
        .testTarget(name: "LampdownTests", dependencies: ["Lampdown"], path: "Tests/LampdownTests")
    ]
)
