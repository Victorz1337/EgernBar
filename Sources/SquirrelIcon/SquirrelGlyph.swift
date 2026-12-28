import CoreGraphics

/// 跃起的松鼠：左下方一条水滴形大尾巴，右侧是向右上方跃出的身体。
///
/// 所有坐标都是为本项目手工绘制的原创矢量，没有使用任何第三方图片素材。
/// 画布为 18×18，原点在左下角，y 轴向上。
package enum SquirrelGlyph {
    package static let canvas: CGFloat = 18

    /// 空心描边的线宽（画布单位）
    package static let outlineWidth: CGFloat = 1.05

    /// 头、耳、背、后腿、前爪连成的一条闭合轮廓
    package static var body: CGPath {
        let path = CGMutablePath()
        path.move(to: p(17.3, 12.6))                                            // 鼻尖
        path.addCurve(to: p(15.0, 15.1), control1: p(17.4, 14.1), control2: p(16.4, 15.1))   // 额头
        path.addCurve(to: p(13.2, 16.9), control1: p(14.75, 15.95), control2: p(14.1, 16.6)) // 耳朵前缘
        path.addCurve(to: p(12.5, 14.4), control1: p(12.6, 16.15), control2: p(12.4, 15.3))  // 耳朵后缘
        path.addCurve(to: p(8.0, 8.35), control1: p(10.05, 13.35), control2: p(8.3, 11.1))   // 背
        path.addCurve(to: p(8.55, 2.15), control1: p(7.7, 6.0), control2: p(7.95, 4.0))      // 臀部到脚跟
        path.addCurve(to: p(10.7, 2.5), control1: p(8.9, 1.1), control2: p(10.45, 1.3))      // 后脚
        path.addCurve(to: p(11.5, 5.45), control1: p(10.92, 3.6), control2: p(10.85, 4.55))  // 大腿
        path.addCurve(to: p(13.65, 6.9), control1: p(12.05, 6.2), control2: p(12.8, 6.6))    // 腹部
        path.addLine(to: p(15.85, 7.7))                                         // 前爪下缘
        path.addCurve(to: p(15.65, 9.55), control1: p(17.05, 8.15), control2: p(16.75, 9.7)) // 爪尖
        path.addLine(to: p(14.3, 9.35))                                         // 前爪上缘
        path.addCurve(to: p(14.5, 10.3), control1: p(13.95, 9.65), control2: p(14.05, 10.2)) // 下巴与前爪间的开口
        path.addCurve(to: p(17.3, 12.6), control1: p(15.95, 10.6), control2: p(17.2, 11.1))  // 下巴
        path.closeSubpath()
        return path
    }

    /// 与身体留出等宽空隙的水滴形尾巴
    package static var tail: CGPath {
        let path = CGMutablePath()
        path.move(to: p(8.75, 13.05))                                           // 尾尖
        path.addCurve(to: p(0.75, 5.2), control1: p(4.3, 11.7), control2: p(1.12, 8.35))
        path.addCurve(to: p(4.05, 1.0), control1: p(0.46, 2.7), control2: p(1.9, 1.0))
        path.addCurve(to: p(6.95, 4.75), control1: p(6.1, 1.0), control2: p(7.17, 2.65))
        path.addCurve(to: p(8.75, 13.05), control1: p(6.68, 7.25), control2: p(6.65, 9.85))
        path.closeSubpath()
        return path
    }

    /// 眼睛：实心时镂空，空心时画成圆点
    package static let eye = CGRect(x: 13.5, y: 11.95, width: 1.95, height: 1.95)

    /// 实心剪影，眼睛镂空
    package static func fill(in context: CGContext) {
        context.addPath(tail)
        context.fillPath()
        context.addPath(body)
        context.addEllipse(in: eye)
        context.fillPath(using: .evenOdd)
    }

    /// 空心描边。线条只向内侧生长，所以外轮廓与实心版完全重合，切换状态时图标不会“跳”。
    package static func outline(in context: CGContext) {
        for path in [tail, body] {
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.addPath(path)
            context.setLineWidth(outlineWidth * 2)
            context.setLineJoin(.round)
            context.strokePath()
            context.restoreGState()
        }
        context.fillEllipse(in: eye.insetBy(dx: 0.12, dy: 0.12))
    }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
}
