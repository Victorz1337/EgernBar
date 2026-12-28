import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("iconset", 2):
    try AppIconArtwork.writeIconset(to: URL(filePath: arguments[1]))
case ("preview", 2):
    try writePNG(Preview.image(), to: URL(filePath: arguments[1]))
default:
    print("""
        用法：
          swift run IconTool iconset <目录.iconset>   生成 App 图标的全部尺寸
          swift run IconTool preview <文件.png>       生成图标预览图
        """)
    exit(64)
}
