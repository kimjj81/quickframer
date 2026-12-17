// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "quickframer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "quickframer",
            path: "Sources/quickframer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreText"),
                .linkedFramework("ImageIO"),
            ]
        ),
    ]
)
