// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Swallow",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Swallow", targets: ["Swallow"])
    ],
    targets: [
        .executableTarget(
            name: "Swallow",
            path: "Sources/Swallow"
        )
    ]
)
