import Foundation
import Testing
@testable import EgernBar

@Suite("事件驱动监视器")
@MainActor
struct TunnelMonitorTests {
    /// 收集监视器推送过来的状态
    @MainActor final class Recorder {
        var phases: [TunnelPhase] = []
        var errors: [VPNError] = []
    }

    private func makeMonitor(_ system: FakeVPNSystem, window: DispatchTimeInterval = .milliseconds(50)) -> (TunnelMonitor, Recorder) {
        let recorder = Recorder()
        return (TunnelMonitor(system: system, coalescingWindow: window) { recorder.phases.append($0) }, recorder)
    }

    @Test("启动时读取一次；没有通知就再也不读，证明没有轮询")
    func doesNotPoll() async throws {
        let system = FakeVPNSystem(services: [.shadowrocket(), .egern()], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system)
        monitor.start()
        #expect(await eventually { recorder.phases == [.disconnected] })
        try await Task.sleep(for: .milliseconds(1500))
        #expect(system.reads == 1)
        withExtendedLifetime(monitor) {}
    }

    @Test("短时间内的一连串通知只读一次")
    func coalescesBursts() async throws {
        let system = FakeVPNSystem(services: [.egern()], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system, window: .milliseconds(150))
        monitor.start()
        #expect(await eventually { recorder.phases == [.disconnected] })
        system.phase = .connected(since: nil)
        for _ in 0..<50 { system.emitEvent() }
        #expect(await eventually { recorder.phases == [.disconnected, .connected(since: nil)] })
        try await Task.sleep(for: .milliseconds(400))
        #expect(system.reads == 2)
        withExtendedLifetime(monitor) {}
    }

    @Test("状态没变时不重复推送，界面不会无谓重绘")
    func publishesOnlyChanges() async throws {
        let system = FakeVPNSystem(services: [.egern()], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system)
        monitor.start()
        #expect(await eventually { recorder.phases.count == 1 })
        system.emitEvent()
        #expect(await eventually { system.reads == 2 })
        monitor.refresh()
        #expect(await eventually { system.reads == 3 })
        #expect(recorder.phases == [.disconnected])
        withExtendedLifetime(monitor) {}
    }

    @Test("重装后服务 ID 变了，能自动换到新的会话")
    func followsRecreatedService() async {
        let old = VPNService.egern(), new = VPNService.egern()
        let system = FakeVPNSystem(services: [old], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system)
        monitor.start()
        #expect(await eventually { recorder.phases == [.disconnected] })

        system.services_ = [.shadowrocket()]
        system.emitEvent()
        #expect(await eventually { recorder.phases.last == .unavailable })

        system.services_ = [.shadowrocket(), new]
        system.emitEvent()
        #expect(await eventually { recorder.phases.last == .disconnected })
        #expect(system.openedServiceIDs == [old.id, new.id])
        withExtendedLifetime(monitor) {}
    }

    @Test("连接和断开只会发给 Egern，不会碰到 Shadowrocket")
    func commandsTargetEgernOnly() async {
        let egern = VPNService.egern()
        let system = FakeVPNSystem(services: [.shadowrocket(), egern], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system)
        monitor.perform(.connect) { recorder.errors.append($0) }
        monitor.perform(.disconnect) { recorder.errors.append($0) }
        #expect(await eventually { system.commands.count == 2 })
        #expect(system.commands.map(\.command) == [.connect, .disconnect])
        #expect(system.commands.allSatisfy { $0.serviceID == egern.id })
        #expect(recorder.errors.isEmpty)
        withExtendedLifetime(monitor) {}
    }

    @Test("请求失败时一定有回音：没有配置、系统拒绝")
    func reportsErrors() async {
        let system = FakeVPNSystem(services: [.shadowrocket()], phase: .disconnected)
        let (monitor, recorder) = makeMonitor(system)
        monitor.perform(.connect) { recorder.errors.append($0) }
        #expect(await eventually { recorder.errors == [.serviceMissing] })
        #expect(system.commands.isEmpty)

        let refusal = VPNError.system(code: 1001, message: "Failed!")
        system.services_ = [.egern()]
        system.startError = refusal
        monitor.perform(.connect) { recorder.errors.append($0) }
        #expect(await eventually { recorder.errors == [.serviceMissing, refusal] })
        withExtendedLifetime(monitor) {}
    }
}
