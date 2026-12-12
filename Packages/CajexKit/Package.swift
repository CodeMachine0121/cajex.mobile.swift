// swift-tools-version: 6.0
import Foundation
import PackageDescription

// The embedded Tailscale node needs `TailscaleKit.xcframework` (iOS device + simulator), built from
// github.com/tailscale/libtailscale by `Scripts/build-libtailscale-xcframework.sh`.
// When it is present it is linked into CajexInfrastructure for iOS and `#if canImport(TailscaleKit)` activates
// the embedded userspace Tailscale node; without it the package still builds and runs (macOS host tests).
let tailscaleKitPath = "Frameworks/TailscaleKit.xcframework"
let packageDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let hasTailscaleKit = FileManager.default.fileExists(
    atPath: packageDirectory.appendingPathComponent(tailscaleKitPath).path
)

let infrastructureDependencies: [Target.Dependency] = hasTailscaleKit
    ? ["CajexDomain", .target(name: "TailscaleKit", condition: .when(platforms: [.iOS]))]
    : ["CajexDomain"]

let tailscaleKitTargets: [Target] = hasTailscaleKit
    ? [.binaryTarget(name: "TailscaleKit", path: tailscaleKitPath)]
    : []

let package = Package(
    name: "CajexKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "CajexDomain", targets: ["CajexDomain"]),
        .library(name: "CajexApplication", targets: ["CajexApplication"]),
        .library(name: "CajexInfrastructure", targets: ["CajexInfrastructure"]),
        .library(name: "CajexFeatures", targets: ["CajexFeatures"]),
    ],
    dependencies: [
        // Terminal emulator (MIT) rendering the Agent PTY on the agent screen; linked into CajexFeatures only.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", .upToNextMinor(from: "1.18.0")),
    ],
    targets: [
        // Pure Swift domain core: zero SwiftUI, UIKit, Network, or Security dependencies.
        .target(
            name: "CajexDomain",
            dependencies: [],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Application use cases: depends strictly on CajexDomain.
        .target(
            name: "CajexApplication",
            dependencies: ["CajexDomain"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Concrete proxies, repositories and monitors: Connect-RPC, embedded Tailscale node, Keychain, NWPathMonitor.
        .target(
            name: "CajexInfrastructure",
            dependencies: infrastructureDependencies,
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // SwiftUI screens and @Observable view models: never imports CajexInfrastructure.
        .target(
            name: "CajexFeatures",
            dependencies: [
                "CajexDomain",
                "CajexApplication",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CajexDomainTests",
            dependencies: ["CajexDomain"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CajexApplicationTests",
            dependencies: ["CajexDomain", "CajexApplication"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CajexInfrastructureTests",
            dependencies: ["CajexDomain", "CajexInfrastructure"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CajexFeaturesTests",
            dependencies: ["CajexDomain", "CajexApplication", "CajexFeatures"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ] + tailscaleKitTargets
)
