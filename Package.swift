// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Alba",
    platforms: [.macOS(.v26)],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "AlbaKit"),
        .executableTarget(
            name: "Alba",
            dependencies: ["AlbaKit"],
            // App code runs on the main thread unless you say otherwise. Swift 5 mode:
            // on macOS 27 SwiftUI evaluates view closures (ForEach, pickers, bindings)
            // on background threads, and Swift 6's runtime isolation checks abort the app there.
            swiftSettings: [.defaultIsolation(MainActor.self), .swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "AlbaKitTests", dependencies: ["AlbaKit"]),
    ]
)
