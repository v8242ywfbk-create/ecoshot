// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EchoShotCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "EchoShotCore", targets: ["EchoShotCore"])],
    targets: [
        .target(name: "EchoShotCore"),
        .testTarget(name: "EchoShotCoreTests", dependencies: ["EchoShotCore"]),
    ]
)
