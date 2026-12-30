// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WinCangjie3",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "WinCangjie3Core",
            targets: ["WinCangjie3Core"]
        )
    ],
    targets: [
        .target(
            name: "WinCangjie3Core",
            path: "Sources/WinCangjie3Core"
        ),
        .testTarget(
            name: "WinCangjie3CoreTests",
            dependencies: ["WinCangjie3Core"],
            path: "Tests/WinCangjie3CoreTests"
        )
    ]
)
