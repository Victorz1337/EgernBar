import AppKit

/// 菜单栏图标的四种静态样式。没有任何动画，状态不变就不会重绘。
package enum StatusIcon: CaseIterable, Sendable {
    /// 实心：已连接
    case connected
    /// 空心：未连接
    case disconnected
    /// 半透明实心：连接中 / 断开中
    case transitioning
    /// 更淡的空心：没有检测到 Egern 的 VPN 配置
    case unavailable

    package static let size = NSSize(width: 18, height: 18)

    package var opacity: CGFloat {
        switch self {
        case .connected, .disconnected: 1
        case .transitioning: 0.5
        case .unavailable: 0.4
        }
    }

    package var isFilled: Bool {
        switch self {
        case .connected, .transitioning: true
        case .disconnected, .unavailable: false
        }
    }

    /// 模板图像：系统只取透明度，并按浅色 / 深色菜单栏和壁纸自动着色。
    package func makeImage() -> NSImage {
        let image = NSImage(size: Self.size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: rect)
            return true
        }
        image.isTemplate = true
        return image
    }

    package func draw(in context: CGContext, rect: CGRect) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / SquirrelGlyph.canvas, y: rect.height / SquirrelGlyph.canvas)
        context.setAlpha(opacity)
        // 先合成到透明图层再统一降低透明度，避免描边重叠处深浅不一
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(gray: 0, alpha: 1)
        context.setStrokeColor(gray: 0, alpha: 1)
        if isFilled { SquirrelGlyph.fill(in: context) } else { SquirrelGlyph.outline(in: context) }
        context.endTransparencyLayer()
        context.restoreGState()
    }
}
