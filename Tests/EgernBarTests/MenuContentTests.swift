import Foundation
import Testing
@testable import EgernBar

@Suite("菜单文案")
struct MenuContentTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("时长格式", arguments: [
        (0, "00:00:00"), (59, "00:00:59"), (60, "00:01:00"), (1510, "00:25:10"), (3661, "01:01:01"),
        (86_399, "23:59:59"), (90_061, "25:01:01"), (360_000, "100:00:00"), (-30, "00:00:00"),
    ])
    func formatsDuration(seconds: Int, expected: String) {
        #expect(MenuContent.duration(from: now, to: now.addingTimeInterval(Double(seconds))) == expected)
    }

    @Test("已连接：显示时长，开关为断开，图标实心")
    func connected() {
        let content = MenuContent(phase: .connected(since: now.addingTimeInterval(-1510)), now: now)
        #expect(content.status == "Egern：已连接 · 00:25:10")
        #expect(content.summary == "Egern：已连接")
        #expect(content.toggleTitle == "断开 Egern")
        #expect(content.toggleCommand == .disconnect)
        #expect(content.icon == .connected)
        #expect(MenuContent(phase: .connected(since: nil), now: now).status == "Egern：已连接")
    }

    @Test("未连接：开关为连接，图标空心")
    func disconnected() {
        let content = MenuContent(phase: .disconnected, now: now)
        #expect(content.status == "Egern：未连接")
        #expect(content.toggleTitle == "连接 Egern")
        #expect(content.toggleCommand == .connect)
        #expect(content.icon == .disconnected)
    }

    @Test("连接中可以取消；断开中暂不可点；两者都用半透明图标")
    func transitioning() {
        let connecting = MenuContent(phase: .connecting, now: now)
        #expect(connecting.status == "Egern：连接中…")
        #expect(connecting.toggleCommand == .disconnect)
        #expect(connecting.icon == .transitioning)
        let disconnecting = MenuContent(phase: .disconnecting, now: now)
        #expect(disconnecting.status == "Egern：断开中…")
        #expect(disconnecting.toggleCommand == nil)
        #expect(disconnecting.icon == .transitioning)
    }

    @Test("没有配置：说明原因，开关置灰，图标更淡")
    func unavailable() {
        let content = MenuContent(phase: .unavailable, now: now)
        #expect(content.status == "未检测到 Egern VPN 配置")
        #expect(content.toggleCommand == nil)
        #expect(content.icon == .unavailable)
    }
}
