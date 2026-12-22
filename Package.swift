// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "Brr", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CGVirtual", linkerSettings: [.linkedFramework("CoreGraphics")]),
        .executableTarget(name: "Brr", dependencies: ["CGVirtual"]),
    ],
    swiftLanguageModes: [.v5])
