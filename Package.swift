// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "simDrop",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "simDrop", targets: ["simDrop"])
    ],
    targets: [
        // 全部实现放在库里，方便单元测试覆盖拖拽、自动关闭等纯逻辑。
        .target(
            name: "SimDropKit",
            path: "Sources/SimDropKit"
        ),
        .executableTarget(
            name: "simDrop",
            dependencies: ["SimDropKit"],
            path: "Sources/simDrop"
        ),
        .testTarget(
            name: "SimDropTests",
            dependencies: ["SimDropKit"],
            path: "Tests/SimDropTests"
        )
    ],
    swiftLanguageVersions: [.v5]
)
