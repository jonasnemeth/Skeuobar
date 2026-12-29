// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Skeuobar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Skeuobar", path: "Sources/Skeuobar")
    ]
)
