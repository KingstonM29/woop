// swift-tools-version: 6.0
import PackageDescription

// Everything that is not a screen lives here, so it can be built and tested
// from the command line with `swift build` and `swift test`, without Xcode
// and without a phone.
let package = Package(
    name: "WoopCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "WoopCore", targets: ["WoopCore"]),
    ],
    targets: [
        .target(name: "WoopCore"),
        .testTarget(name: "WoopCoreTests", dependencies: ["WoopCore"]),
    ]
)
