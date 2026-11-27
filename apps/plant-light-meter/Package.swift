// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LightMeterCore",
    products: [.library(name: "LightMeterCore", targets: ["LightMeterCore"])],
    targets: [
        .target(name: "LightMeterCore"),
        .testTarget(name: "LightMeterCoreTests", dependencies: ["LightMeterCore"])
    ]
)
