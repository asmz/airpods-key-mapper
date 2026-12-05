// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirPodsKeyMapper",
    platforms: [.macOS("14.2")],
    targets: [
        // Platform-independent logic (settings, press decisions, in-call log parsing). Unit tested.
        .target(name: "KeyMapperCore"),
        // The menu bar app.
        .executableTarget(
            name: "AirPodsKeyMapper",
            dependencies: ["KeyMapperCore"]
        ),
        .testTarget(
            name: "KeyMapperCoreTests",
            dependencies: ["KeyMapperCore"]
        ),
    ]
)
