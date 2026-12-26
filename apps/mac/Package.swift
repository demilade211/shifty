// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Shifty",
    platforms: [.macOS("14.2")],
    targets: [
        .target(name: "ShiftyCore"),
        .executableTarget(name: "Shifty", dependencies: ["ShiftyCore"]),
        .testTarget(name: "ShiftyCoreTests", dependencies: ["ShiftyCore"]),
    ]
)
