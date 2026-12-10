// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NummusCore",
    products: [
        .library(name: "NummusCore", targets: ["NummusCore"])
    ],
    targets: [
        .target(name: "NummusCore"),
        .testTarget(name: "NummusCoreTests", dependencies: ["NummusCore"]),
    ]
)
