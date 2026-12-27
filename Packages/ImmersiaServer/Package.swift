// swift-tools-version: 6.2

import PackageDescription

// The iPhone's side of Immersia's server (v2 PRD section 9): the configuration that turns it on, Convex's HTTP API
// behind a small interface, Accounts, push tokens, the picture upload path, the revealed album's pictures and the age
// 16-or-over rule. It has no dependency: personal Films never import it, and nothing in it runs unless the server is
// configured.
let package = Package(
    name: "ImmersiaServer",
    platforms: [
        .iOS(.v26),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "ImmersiaServer",
            targets: ["ImmersiaServer"]
        )
    ],
    targets: [
        .target(
            name: "ImmersiaServer"
        ),
        .testTarget(
            name: "ImmersiaServerTests",
            dependencies: ["ImmersiaServer"]
        )
    ],
    swiftLanguageModes: [.v6]
)
