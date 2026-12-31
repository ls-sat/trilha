// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Trilha",
    defaultLocalization: "pt-BR",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TrilhaCore",
            targets: ["TrilhaCore"]
        ),
        .executable(
            name: "Trilha",
            targets: ["TrilhaApp"]
        )
    ],
    targets: [
        .target(
            name: "TrilhaCore",
            path: "Sources/TrilhaCore"
        ),
        .executableTarget(
            name: "TrilhaApp",
            dependencies: ["TrilhaCore"],
            path: "Sources/TrilhaApp"
        ),
        .testTarget(
            name: "TrilhaCoreTests",
            dependencies: ["TrilhaCore"],
            path: "Tests/TrilhaCoreTests"
        )
    ]
)
