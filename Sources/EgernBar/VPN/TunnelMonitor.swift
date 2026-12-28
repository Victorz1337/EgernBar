import Foundation

enum TunnelCommand: Equatable, Sendable {
    case connect, disconnect
}

/// 事件驱动的隧道监视器。
///
/// 没有轮询，也没有常驻定时器。只在以下时刻读一次状态：
/// 收到系统通知、休眠唤醒、用户打开菜单、用户点了开关。
/// 所有系统调用都在自己的串行队列上执行，不会卡住界面。
final class TunnelMonitor: @unchecked Sendable {
    typealias PhaseHandler = @MainActor @Sendable (TunnelPhase) -> Void
    typealias ErrorHandler = @MainActor @Sendable (VPNError) -> Void

    private let system: any VPNSystem
    private let coalescingWindow: DispatchTimeInterval
    private let onChange: PhaseHandler
    private let queue = DispatchQueue(label: "EgernBar.TunnelMonitor", qos: .utility)

    // 以下状态只在 queue 上访问
    private var observation: AnyObject?
    private var serviceID: String?
    private var session: (any VPNSession)?
    private var lastPhase: TunnelPhase?
    private var refreshIsScheduled = false

    init(system: any VPNSystem, coalescingWindow: DispatchTimeInterval = .milliseconds(150), onChange: @escaping PhaseHandler) {
        self.system = system
        self.coalescingWindow = coalescingWindow
        self.onChange = onChange
    }

    /// 注册系统通知并读取初始状态
    func start() {
        queue.async { [self] in
            observation = system.observeChanges(queue: queue) { [weak self] in self?.scheduleRefresh() }
            refreshNow()
        }
    }

    /// 立即同步一次（休眠唤醒、打开菜单时调用）
    func refresh() {
        queue.async { [self] in refreshNow() }
    }

    /// 发出连接或断开请求。`onError` 只在请求没能发出时调用；请求发出后是否生效由 `CommandTracker` 判断。
    func perform(_ command: TunnelCommand, onError: @escaping ErrorHandler) {
        queue.async(qos: .userInitiated) { [self] in
            refreshNow()  // 先确认配置还在，避免对着已失效的会话发请求
            do throws(VPNError) {
                guard let session else { throw .serviceMissing }
                switch command {
                case .connect: try session.start()
                case .disconnect: try session.stop()
                }
                refreshNow()
            } catch {
                onMain { onError(error) }
            }
        }
    }

    /// 一次连接或断开会连续触发好几条系统通知，合并到一个短窗口里只读一次。
    /// 从第一条通知开始计时，所以即使通知源源不断，也不会一直拖着不刷新。
    private func scheduleRefresh() {
        guard !refreshIsScheduled else { return }
        refreshIsScheduled = true
        queue.asyncAfter(deadline: .now() + coalescingWindow) { [weak self] in
            guard let self else { return }
            refreshIsScheduled = false
            refreshNow()
        }
    }

    private func refreshNow() {
        // 每次都重新查找服务，重装 Egern 或重建 VPN 配置后能自动跟上
        let service = VPNService.egern(in: system.services())
        if session == nil || service?.id != serviceID {
            serviceID = service?.id
            session = service.flatMap { service in
                system.openSession(serviceID: service.id, queue: queue) { [weak self] in self?.scheduleRefresh() }
            }
        }
        let phase = session?.phase() ?? .unavailable
        if phase == .unavailable { session = nil }  // 会话已失效，下次重新打开
        guard phase != lastPhase else { return }
        lastPhase = phase
        onMain { [onChange] in onChange(phase) }
    }

    private func onMain(_ action: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(action) }
    }
}
