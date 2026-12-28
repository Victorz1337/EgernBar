import SquirrelIcon
import SwiftUI

/// App 图标：夜空蓝底上的暖橙松鼠，与菜单栏图标共用同一份矢量路径。
enum AppIconArtwork {
    /// 在 1024 设计稿上作画，再缩放到目标像素
    static func image(pixels: Int) -> CGImage {
        let scale = CGFloat(pixels) / 1024
        // 小尺寸下放大松鼠，保证 16 / 32 像素时仍能辨认
        let glyph = squirrel(pixels: pixels, size: pixels <= 32 ? 700 : 600)
        return render(width: pixels, height: pixels) { context in
            context.scaleBy(x: scale, y: scale)

            // 系统标准图标网格：1024 画布居中 824 的连续圆角方形
            let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
            let shape = RoundedRectangle(cornerRadius: 185.4, style: .continuous).path(in: plate).cgPath

            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 22 * scale, color: rgb(0x000000, 0.32))
            context.setFillColor(rgb(0x141B3A))
            context.addPath(shape)
            context.fillPath()
            context.restoreGState()

            context.saveGState()
            context.addPath(shape)
            context.clip()
            context.drawLinearGradient(gradient(rgb(0x3A4E8A), rgb(0x141B3A)), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
            let light = CGPoint(x: 330, y: 860)
            context.drawRadialGradient(gradient(rgb(0xFFFFFF, 0.2), rgb(0xFFFFFF, 0)), startCenter: light, startRadius: 0, endCenter: light, endRadius: 620, options: [])
            // 顶部边缘的一线高光
            context.addPath(shape)
            context.setLineWidth(6)
            context.replacePathWithStrokedPath()
            context.clip()
            context.drawLinearGradient(gradient(rgb(0xFFFFFF, 0.4), rgb(0xFFFFFF, 0)), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
            context.restoreGState()

            context.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 26 * scale, color: rgb(0x000000, 0.3))
            context.interpolationQuality = .none
            context.draw(glyph, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        }
    }

    /// 单独一层的渐变松鼠
    private static func squirrel(pixels: Int, size: CGFloat) -> CGImage {
        render(width: pixels, height: pixels) { context in
            context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
            context.saveGState()
            context.translateBy(x: 512 - size / 2, y: 512 - size / 2)
            context.scaleBy(x: size / SquirrelGlyph.canvas, y: size / SquirrelGlyph.canvas)
            SquirrelGlyph.fill(in: context)
            context.restoreGState()
            context.setBlendMode(.sourceIn)
            context.drawLinearGradient(gradient(rgb(0xFFCF85), rgb(0xFF7F3E)), start: CGPoint(x: 512, y: 780), end: CGPoint(x: 512, y: 240),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    /// 生成 iconutil 需要的 .iconset 目录。
    ///
    /// 不提供 16 和 32 的 1x 版本：实测 macOS 27 会给它们套上一圈灰底框。缺省时系统改用大图缩放，显示正常。
    static func writeIconset(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            if points >= 128 {
                try writePNG(image(pixels: points), to: directory.appending(path: "icon_\(points)x\(points).png"))
            }
            try writePNG(image(pixels: points * 2), to: directory.appending(path: "icon_\(points)x\(points)@2x.png"))
        }
    }
}
