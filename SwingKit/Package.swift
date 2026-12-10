// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SwingKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SwingKit", targets: ["SwingKit"]),
        .library(name: "SwingAgent", targets: ["SwingAgent"]),
        .executable(name: "swingctl", targets: ["swingctl"]),
    ],
    targets: [
        .target(name: "SwingKit"),
        // The local MCP server: tools an agent can call, all computed on this machine.
        .target(name: "SwingAgent", dependencies: ["SwingKit"]),
        .executableTarget(name: "swingctl", dependencies: ["SwingKit", "SwingAgent"]),
        .testTarget(name: "SwingKitTests", dependencies: ["SwingKit"]),
        .testTarget(name: "SwingAgentTests", dependencies: ["SwingAgent", "SwingKit"]),
    ]
)
