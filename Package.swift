// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Penumbra",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Penumbra", path: "Sources/Penumbra"),
        .testTarget(name: "PenumbraTests", dependencies: ["Penumbra"], path: "Tests/PenumbraTests")
    ]
)
