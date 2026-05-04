// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "IlGrillo",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", branch: "main")
    ],
    targets: [
        .executableTarget(
            name: "IlGrillo",
            dependencies: [
                .product(name: "WhisperKit", package: "WhisperKit")
            ],
            path: "Sources/IlGrillo",
            resources: [
                .copy("../../Resources/Info.plist")
            ]
        )
    ]
)