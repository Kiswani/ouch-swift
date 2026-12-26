// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Ouch",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "Ouch", targets: ["Ouch"])],
    targets: [
        .target(name: "Ouch", path: "Sources/Ouch", resources: [.process("Resources")]),
        .testTarget(name: "OuchTests", dependencies: ["Ouch"], path: "Tests/OuchTests"),
    ]
)
