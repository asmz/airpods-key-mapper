// swift-tools-version: 6.0
import PackageDescription

// Layers, inner to outer: Core ← App ← System / UI ← AirPodsKeyMapper (composition root).
let package = Package(
    name: "AirPodsKeyMapper",
    platforms: [.macOS("14.2")],
    products: [
        .executable(name: "AirPodsKeyMapper", targets: ["AirPodsKeyMapper"]),
        // Listed as a product so that Xcode creates a scheme for it; SwiftUI previews need a library scheme.
        .library(name: "KeyMapperUI", targets: ["KeyMapperUI"]),
    ],
    targets: [
        // Domain logic with no platform dependencies: settings, press decisions, in-call log parsing.
        .target(name: "KeyMapperCore"),
        // Application state (AppModel) and the protocols for the macOS services it uses.
        .target(name: "KeyMapperApp", dependencies: ["KeyMapperCore"]),
        // macOS implementations of those services: Now Playing, log watching, key events, permissions.
        .target(name: "KeyMapperSystem", dependencies: ["KeyMapperApp", "KeyMapperCore"]),
        // SwiftUI views and windows, with previews.
        .target(name: "KeyMapperUI", dependencies: ["KeyMapperApp", "KeyMapperCore"]),
        // The menu bar app: wires the real services into AppModel.
        .executableTarget(
            name: "AirPodsKeyMapper",
            dependencies: ["KeyMapperApp", "KeyMapperSystem", "KeyMapperUI"]
        ),
        .testTarget(name: "KeyMapperCoreTests", dependencies: ["KeyMapperCore"]),
        .testTarget(name: "KeyMapperAppTests", dependencies: ["KeyMapperApp", "KeyMapperCore"]),
    ]
)
