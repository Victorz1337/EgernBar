// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EgernBar",
    platforms: [.macOS(.v14)],
    targets: [
        // 菜单栏 App 本体
        .executableTarget(name: "EgernBar", dependencies: ["SquirrelIcon"]),
        // 原创松鼠矢量图形，App 与图标工具共用同一份路径
        .target(name: "SquirrelIcon"),
        // 开发用小工具：生成 AppIcon.iconset 和图标预览图，不会打进 App
        .executableTarget(name: "IconTool", dependencies: ["SquirrelIcon"]),
        .testTarget(name: "EgernBarTests", dependencies: ["EgernBar", "SquirrelIcon"]),
    ]
)
