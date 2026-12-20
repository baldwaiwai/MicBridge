// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MicBridgeReceiver",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MicBridgeReceiver", targets: ["MicBridgeReceiver"])
    ],
    targets: [
        .executableTarget(name: "MicBridgeReceiver")
    ]
)
