import AppKit
import SquirrelIcon
import Testing

@Suite("菜单栏图标")
@MainActor
struct StatusIconTests {
    /// 把图标画到 36×36 像素（2x）的位图上，返回每个像素的不透明度，[行][列]，左上角为原点
    private func alpha(_ icon: StatusIcon, scale: Int = 2) throws -> [[Double]] {
        let side = 18 * scale
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = StatusIcon.size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.makeImage().draw(in: NSRect(origin: .zero, size: StatusIcon.size))
        return (0..<side).map { y in (0..<side).map { x in Double(bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) } }
    }
    private func ink(_ pixels: [[Double]]) -> Double { pixels.joined().reduce(0, +) }
    private func bounds(_ pixels: [[Double]]) -> [Int] {
        let rows = pixels.indices.filter { y in pixels[y].contains { $0 > 0.1 } }
        let columns = pixels[0].indices.filter { x in pixels.contains { $0[x] > 0.1 } }
        return [rows.first ?? -1, rows.last ?? -1, columns.first ?? -1, columns.last ?? -1]
    }

    @Test("都是 18×18 的模板图像，由系统自动着色", arguments: StatusIcon.allCases)
    func isTemplate(icon: StatusIcon) {
        let image = icon.makeImage()
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 18, height: 18))
    }

    @Test("实心与空心反差明显，但外轮廓完全一致，切换时不会跳动")
    func solidVersusOutline() throws {
        let solid = try alpha(.connected), outline = try alpha(.disconnected)
        #expect(ink(solid) > ink(outline) * 1.4)
        #expect(bounds(solid) == bounds(outline))
    }

    @Test("眼睛：实心版镂空，空心版是圆点")
    func eye() throws {
        let row = Int((18 - SquirrelGlyph.eye.midY) * 2), column = Int(SquirrelGlyph.eye.midX * 2)
        #expect(try alpha(.connected)[row][column] < 0.05)
        #expect(try alpha(.disconnected)[row][column] > 0.95)
    }

    @Test("过渡状态是半透明实心；未检测到配置时更淡")
    func opacity() throws {
        let transitioning = try alpha(.transitioning).joined().max() ?? 0
        #expect(abs(transitioning - 0.5) < 0.02)
        let unavailable = try alpha(.unavailable).joined().max() ?? 0
        #expect(abs(unavailable - 0.4) < 0.02)
    }

    @Test("图形完整落在画布内，四周留有余量", arguments: StatusIcon.allCases)
    func fitsCanvas(icon: StatusIcon) throws {
        let pixels = try alpha(icon)
        #expect(pixels.first!.allSatisfy { $0 == 0 } && pixels.last!.allSatisfy { $0 == 0 })
        #expect(pixels.allSatisfy { $0.first == 0 && $0.last == 0 })
    }
}
