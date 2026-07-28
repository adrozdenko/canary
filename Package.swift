// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Canary",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Canary", path: "Sources/Canary")
    ]
)
