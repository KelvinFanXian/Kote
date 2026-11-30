// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kote",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Kote", targets: ["Kote"])],
    targets: [
        .executableTarget(
            name: "Kote",
            resources: [.process("Resources")]
        )
    ]
)
