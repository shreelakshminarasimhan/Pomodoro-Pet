// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PomodoroPet",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "PomodoroPet",
            path: "Sources/PomodoroPet"
        )
    ]
)
