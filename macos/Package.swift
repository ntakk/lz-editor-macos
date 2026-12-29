// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LZEditorNative",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "LZEditor", targets: ["LZEditorApp"]),
        .library(name: "LZEditorCore", targets: ["LZEditorCore"]),
    ],
    targets: [
        .target(
            name: "LZEditorCore",
            path: "Sources/LZEditorCore"
        ),
        .executableTarget(
            name: "LZEditorApp",
            dependencies: ["LZEditorCore"],
            path: "Sources/LZEditorApp"
        ),
        .testTarget(
            name: "LZEditorCoreTests",
            dependencies: ["LZEditorCore"],
            path: "Tests/LZEditorCoreTests"
        ),
        .testTarget(
            name: "LZEditorAppTests",
            dependencies: ["LZEditorApp", "LZEditorCore"],
            path: "Tests/LZEditorAppTests"
        ),
    ]
)
