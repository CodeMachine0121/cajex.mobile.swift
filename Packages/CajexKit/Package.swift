// swift-tools-version: 6.0
import PackageDescription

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
        // Concrete proxies and repositories: Connect-RPC, Keychain, Network monitor.
        .target(
            name: "CajexInfrastructure",
            dependencies: ["CajexDomain"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // SwiftUI screens and @Observable view models: never imports CajexInfrastructure.
        .target(
            name: "CajexFeatures",
            dependencies: ["CajexDomain", "CajexApplication"],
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
    ]
)
