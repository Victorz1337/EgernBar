import Dispatch

/// 系统 VPN 接口的最小抽象。真实实现是 `SystemVPN`，单元测试换成假实现，绝不触碰真实网络。
protocol VPNSystem: Sendable {
    /// 当前已启用的 VPN 服务（所有 App 的）
    func services() -> [VPNService]

    /// 打开某条服务的会话，状态变化时在 `queue` 上回调。只读，不会启动或停止 VPN。
    func openSession(serviceID: String, queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> (any VPNSession)?

    /// 监听 VPN 配置和网络状态的变化。返回的对象被释放时自动停止监听；注册失败返回 nil。
    func observeChanges(queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> AnyObject?
}

protocol VPNSession: AnyObject {
    /// 是否成功订阅了状态变化通知
    var isObserving: Bool { get }
    /// 读取当前阶段
    func phase() -> TunnelPhase
    /// 请求连接。只代表请求已发出，是否连上要看后续状态。
    func start() throws(VPNError)
    /// 请求断开。同上。
    func stop() throws(VPNError)
}

enum VPNError: Error, Equatable {
    /// 没有 Egern 的 VPN 配置
    case serviceMissing
    /// 系统接口直接拒绝了请求
    case system(code: Int32, message: String)
}
