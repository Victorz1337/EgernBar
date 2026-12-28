import Foundation
@testable import EgernBar

/// 完全在内存里运行的假 VPN 系统，测试绝不会碰到真实网络。
final class FakeVPNSystem: VPNSystem, @unchecked Sendable {
    private let lock = NSLock()
    private var _services: [VPNService]
    private var _phase: TunnelPhase
    private var _reads = 0
    private var _openedServiceIDs: [String] = []
    private var _commands: [(serviceID: String, command: TunnelCommand)] = []
    private var _startError: VPNError?
    private var emitters: [(queue: DispatchQueue, onEvent: @Sendable () -> Void)] = []

    init(services: [VPNService], phase: TunnelPhase) {
        _services = services
        _phase = phase
    }

    var services_: [VPNService] { get { lock.withLock { _services } } set { lock.withLock { _services = newValue } } }
    var phase: TunnelPhase { get { lock.withLock { _phase } } set { lock.withLock { _phase = newValue } } }
    var startError: VPNError? { get { lock.withLock { _startError } } set { lock.withLock { _startError = newValue } } }
    /// 状态被读取了多少次，用来证明没有轮询
    var reads: Int { lock.withLock { _reads } }
    var openedServiceIDs: [String] { lock.withLock { _openedServiceIDs } }
    var commands: [(serviceID: String, command: TunnelCommand)] { lock.withLock { _commands } }

    /// 模拟系统发来一条通知
    func emitEvent() {
        for emitter in lock.withLock({ emitters }) { emitter.queue.async(execute: emitter.onEvent) }
    }

    func services() -> [VPNService] { services_ }

    func openSession(serviceID: String, queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> (any VPNSession)? {
        lock.withLock { _openedServiceIDs.append(serviceID) }
        return FakeSession(serviceID: serviceID, system: self)
    }

    func observeChanges(queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> AnyObject? {
        lock.withLock { emitters.append((queue, onEvent)) }
        return NSObject()
    }

    fileprivate func readPhase() -> TunnelPhase {
        lock.withLock { _reads += 1; return _phase }
    }
    fileprivate func record(_ command: TunnelCommand, serviceID: String) throws(VPNError) {
        if command == .connect, let startError { throw startError }
        lock.withLock { _commands.append((serviceID, command)) }
    }
}

private final class FakeSession: VPNSession {
    let serviceID: String
    let system: FakeVPNSystem
    let isObserving = true

    init(serviceID: String, system: FakeVPNSystem) {
        self.serviceID = serviceID
        self.system = system
    }
    func phase() -> TunnelPhase { system.readPhase() }
    func start() throws(VPNError) { try system.record(.connect, serviceID: serviceID) }
    func stop() throws(VPNError) { try system.record(.disconnect, serviceID: serviceID) }
}

extension VPNService {
    /// ID 每次随机生成：代码里不允许依赖任何固定的 UUID
    static func egern(id: String = UUID().uuidString) -> VPNService {
        VPNService(id: id, name: "Egern", bundleID: "com.bytecrossing.Egern")
    }
    static func shadowrocket(id: String = UUID().uuidString) -> VPNService {
        VPNService(id: id, name: "Shadowrocket", bundleID: "com.liguangming.Shadowrocket")
    }
}

/// 等待条件成立；超时返回 false
@MainActor
func eventually(within timeout: Duration = .seconds(3), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}
