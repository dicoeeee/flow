// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Flow",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FlowCore", targets: ["FlowCore"]),
        .executable(name: "Flow", targets: ["Flow"])
    ],
    targets: [
        .target(name: "FlowCore"),
        .executableTarget(name: "Flow", dependencies: ["FlowCore"]),
        .testTarget(name: "FlowCoreTests", dependencies: ["FlowCore"])
    ]
)
