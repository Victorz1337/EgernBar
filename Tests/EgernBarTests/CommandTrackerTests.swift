import Testing
@testable import EgernBar

@Suite("连接 / 断开结果判断")
struct CommandTrackerTests {
    private func verdicts(_ command: TunnelCommand, _ phases: [TunnelPhase]) -> [CommandTracker.Verdict] {
        var tracker = CommandTracker(command)
        return phases.map { tracker.observe($0) }
    }

    @Test("正常连接")
    func connects() {
        #expect(verdicts(.connect, [.connecting, .connected(since: nil)]) == [.waiting, .succeeded])
    }

    @Test("刚发出请求时仍是未连接，不算失败")
    func toleratesInitialState() {
        #expect(verdicts(.connect, [.disconnected, .connecting, .connected(since: nil)]) == [.waiting, .waiting, .succeeded])
    }

    @Test("连接中途掉回未连接，判为失败")
    func connectionDrops() {
        #expect(verdicts(.connect, [.connecting, .disconnecting, .disconnected]) == [.waiting, .waiting, .failed])
    }

    @Test("正常断开")
    func disconnects() {
        #expect(verdicts(.disconnect, [.disconnecting, .disconnected]) == [.waiting, .succeeded])
    }

    @Test("断开后被按需连接重新拉起，仍算断开成功")
    func onDemandReconnect() {
        #expect(verdicts(.disconnect, [.connected(since: nil), .disconnecting, .connecting]) == [.waiting, .waiting, .succeeded])
    }

    @Test("到时限：毫无动静算失败，正在变化则继续等")
    func deadline() {
        #expect(CommandTracker(.connect).verdictAtDeadline == .failed)
        #expect(CommandTracker(.disconnect).verdictAtDeadline == .failed)
        var tracker = CommandTracker(.connect)
        _ = tracker.observe(.connecting)
        #expect(tracker.verdictAtDeadline == .waiting)
    }
}
