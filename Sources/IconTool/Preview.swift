import AppKit
import SquirrelIcon

/// 图标验收图：浅色与深色菜单栏下的各个状态（实际大小、像素放大、矢量放大），以及 App 图标的各个尺寸。
enum Preview {
    private static let states: [(icon: StatusIcon, title: String)] = [
        (.connected, "已连接"), (.disconnected, "未连接"), (.transitioning, "连接中 / 断开中"), (.unavailable, "未检测到配置"),
    ]

    static func image() -> CGImage {
        let width = 1600, height = 1330
        return render(width: width, height: height) { context in
            context.setFillColor(rgb(0xFFFFFF))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            panel(context, y: 890, dark: false)
            panel(context, y: 450, dark: true)
            appIcons(context, y: 0)
        }
    }

    // MARK: 菜单栏状态

    private static func panel(_ context: CGContext, y: CGFloat, dark: Bool) {
        let ink = dark ? rgb(0xFFFFFF, 0.92) : rgb(0x000000, 0.85), note = dark ? rgb(0xFFFFFF, 0.6) : rgb(0x000000, 0.55)
        context.setFillColor(dark ? rgb(0x1C1C1F) : rgb(0xF2F2F5))
        context.fill(CGRect(x: 0, y: y, width: 1600, height: 440))

        // 模拟菜单栏：左半是 Retina（2x），右半是普通屏幕（1x），都按实际像素绘制
        let bar = CGRect(x: 0, y: y + 380, width: 1600, height: 60)
        context.setFillColor(dark ? rgb(0x303036) : rgb(0xDCDDE3))
        context.fill(bar)
        text(dark ? "深色菜单栏" : "浅色菜单栏", at: CGPoint(x: 40, y: bar.minY + 18), size: 20, color: ink, weight: .medium)
        text("Retina 2x 实际像素", at: CGPoint(x: 400, y: bar.minY + 20), size: 16, color: note)
        text("普通屏 1x 实际像素", at: CGPoint(x: 1010, y: bar.minY + 20), size: 16, color: note)
        context.interpolationQuality = .none
        for (index, state) in states.enumerated() {
            let offset = CGFloat(index)
            context.draw(tinted(state.icon, pixels: 36, ink), in: CGRect(x: 600 + offset * 66, y: bar.minY + 12, width: 36, height: 36))
            context.draw(tinted(state.icon, pixels: 18, ink), in: CGRect(x: 1190 + offset * 44, y: bar.minY + 21, width: 18, height: 18))
        }

        for (index, state) in states.enumerated() {
            let x = 40 + CGFloat(index) * 395
            // 矢量放大
            context.draw(tinted(state.icon, pixels: 230, ink), in: CGRect(x: x, y: y + 95, width: 230, height: 230))
            // 2x 像素放大 3 倍
            context.draw(tinted(state.icon, pixels: 36, ink), in: CGRect(x: x + 245, y: y + 105, width: 108, height: 108))
            text(state.title, at: CGPoint(x: x + 4, y: y + 40), size: 22, color: ink, weight: .semibold)
            text("像素放大", at: CGPoint(x: x + 266, y: y + 78), size: 14, color: note)
        }
    }

    /// 取 App 实际使用的模板图像，按系统的方式只保留透明度再着色
    private static func tinted(_ icon: StatusIcon, pixels: Int, _ color: CGColor) -> CGImage {
        let image = icon.makeImage()
        return render(width: pixels, height: pixels) { context in
            image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
            context.setBlendMode(.sourceIn)
            context.setFillColor(color)
            context.fill(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        }
    }

    // MARK: App 图标

    private static func appIcons(_ context: CGContext, y: CGFloat) {
        text("App 图标", at: CGPoint(x: 40, y: y + 400), size: 22, color: rgb(0x000000, 0.85), weight: .semibold)
        context.interpolationQuality = .high
        var x: CGFloat = 40
        for pixels in [384, 256, 128, 64, 32] {
            context.draw(AppIconArtwork.image(pixels: pixels), in: CGRect(x: x, y: y + 20, width: CGFloat(pixels), height: CGFloat(pixels)))
            x += CGFloat(pixels) + 40
        }
        context.setFillColor(rgb(0x1C1C1F))
        context.fill(CGRect(x: 1140, y: y, width: 460, height: 440))
        context.draw(AppIconArtwork.image(pixels: 384), in: CGRect(x: 1178, y: y + 28, width: 384, height: 384))
    }

    private static func text(_ string: String, at point: CGPoint, size: CGFloat, color: CGColor, weight: NSFont.Weight = .regular) {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(cgColor: color)!]
        NSAttributedString(string: string, attributes: attributes).draw(at: point)
    }
}
