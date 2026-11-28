// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LightMeterCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LightMeterCore", targets: ["LightMeterCore"])],
    targets: [
        .target(name: "LightMeterCore"),
        .testTarget(name: "LightMeterCoreTests", dependencies: ["LightMeterCore"])
    ]
)
