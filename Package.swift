// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WinTab",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(
            name: "SafePanel",
            path: "Sources/SafePanel",
            publicHeadersPath: "include"
        ),
        .executableTarget(
            name: "WinTab",
            dependencies: ["SafePanel"],
            path: "Sources",
            exclude: ["SafePanel"],
            resources: [
                .copy("../Resources/Info.plist")
            ]
        )
    ]
)
