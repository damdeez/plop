// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Plop",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Plop"),
        .testTarget(name: "PlopTests", dependencies: ["Plop"]),
    ]
)
