// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SylMCPProxy",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "syl-mcp", targets: ["syl-mcp"]),
        .library(name: "SylMCPProxyCore", targets: ["SylMCPProxyCore"])
    ],
    targets: [
        .target(
            name: "SylMCPProxyCore"
        ),
        .executableTarget(
            name: "syl-mcp",
            dependencies: ["SylMCPProxyCore"]
        ),
        .testTarget(
            name: "SylMCPProxyTests",
            dependencies: ["SylMCPProxyCore"]
        )
    ]
)
