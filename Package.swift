// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Wickwatch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Wickwatch"),
        .testTarget(name: "WickwatchTests", dependencies: ["Wickwatch"])
    ]
)
