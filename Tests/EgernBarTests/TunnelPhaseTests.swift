import Foundation
import SystemConfiguration
import Testing
@testable import EgernBar

@Suite("状态解析")
struct TunnelPhaseTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("系统状态码与阶段一一对应", arguments: [
        (-1, TunnelPhase.unavailable), (0, .disconnected), (1, .connecting), (2, .connected(since: nil)), (3, .disconnecting), (99, .unavailable),
    ])
    func mapsStatus(raw: Int, expected: TunnelPhase) {
        #expect(TunnelPhase(details: ["Status": raw], fallback: .invalid) == expected)
    }

    @Test("以扩展状态为准：GetStatus 的缓存值过期时不会误报未连接")
    func detailsBeatStaleCache() {
        #expect(TunnelPhase(details: ["Status": 2], fallback: .disconnected) == .connected(since: nil))
        #expect(TunnelPhase(details: ["Status": 0], fallback: .connected) == .disconnected)
    }

    @Test("扩展状态缺失时退回 GetStatus")
    func usesFallback() {
        #expect(TunnelPhase(details: [:], fallback: .connecting) == .connecting)
        #expect(TunnelPhase(details: [:], fallback: .invalid) == .unavailable)
    }

    @Test("优先使用系统记录的连接时间")
    func readsStatusChangeTime() {
        let since = now.addingTimeInterval(-1510)
        let details: [String: Any] = ["Status": 2, "LastStatusChangeTime": since, "VPN": ["ConnectTime": 10]]
        #expect(TunnelPhase(details: details, fallback: .invalid, now: now, uptime: 5000) == .connected(since: since))
    }

    @Test("没有日期时，用开机秒数换算连接时间")
    func convertsUptime() {
        let details: [String: Any] = ["Status": 2, "VPN": ["ConnectTime": 4000]]
        #expect(TunnelPhase(details: details, fallback: .invalid, now: now, uptime: 5000.4) == .connected(since: now.addingTimeInterval(-1000)))
    }

    @Test("连接时间缺失或不合理时，只显示已连接", arguments: [0, -5, 9999])
    func rejectsBadUptime(connectTime: Int) {
        let details: [String: Any] = ["Status": 2, "VPN": ["ConnectTime": connectTime]]
        #expect(TunnelPhase(details: details, fallback: .invalid, now: now, uptime: 5000) == .connected(since: nil))
    }
}
