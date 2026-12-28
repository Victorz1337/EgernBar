import Foundation
import SystemConfiguration

/// 基于系统公开框架 SystemConfiguration 的真实实现。
///
/// 连接和断开使用 `SCNetworkConnectionStart` / `SCNetworkConnectionStop`，
/// 与系统自带的 `scutil --nc start/stop` 是同一组接口、同样的参数，因此不必再启动子进程。
final class SystemVPN: VPNSystem, @unchecked Sendable {
    /// 仅用于读取；SCDynamicStore 的读取是线程安全的
    private let store = SCDynamicStoreCreate(nil, "EgernBar" as CFString, nil, nil)

    /// 收到这些键的变化通知时才去读一次状态
    private static let observedPatterns = [
        "State:/Network/Service/[^/]+/VPN",        // 任意 VPN 会话建立、变化或消失（这里的 ID 与服务 ID 不同，只当作信号）
        "State:/Network/Global/IPv4",              // 主网络切换
        "Setup:/Network/Service/[^/]+/Interface",  // 新增、删除、停用或重建 VPN 配置
    ]

    func services() -> [VPNService] {
        let patterns = ["Setup:/Network/Service/[^/]+", "Setup:/Network/Service/[^/]+/Interface"]
        guard let store, let values = SCDynamicStoreCopyMultiple(store, nil, patterns as CFArray) as? [String: [String: Any]] else { return [] }
        return VPNService.parse(values)
    }

    func openSession(serviceID: String, queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> (any VPNSession)? {
        SystemVPNSession(serviceID: serviceID, queue: queue, onEvent: onEvent)
    }

    func observeChanges(queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) -> AnyObject? {
        StoreObservation(patterns: Self.observedPatterns, queue: queue, onEvent: onEvent)
    }
}

// MARK: - 会话

private final class SystemVPNSession: VPNSession {
    private let connection: SCNetworkConnection
    let isObserving: Bool

    init?(serviceID: String, queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) {
        let handler = EventHandler(onEvent)
        var context = SCNetworkConnectionContext(
            version: 0, info: handler.pointer,
            retain: { EventHandler.retain($0) }, release: { EventHandler.release($0) }, copyDescription: nil)
        guard let connection = SCNetworkConnectionCreateWithServiceID(
            nil, serviceID as CFString, { _, _, info in EventHandler.fire(info) }, &context) else { return nil }
        self.connection = connection
        isObserving = SCNetworkConnectionSetDispatchQueue(connection, queue)
    }

    deinit {
        // 只是取消订阅。会话由 Egern 持有，释放这个引用不会影响 VPN。
        SCNetworkConnectionSetDispatchQueue(connection, nil)
    }

    func phase() -> TunnelPhase {
        let details = SCNetworkConnectionCopyExtendedStatus(connection) as? [String: Any] ?? [:]
        return TunnelPhase(details: details, fallback: SCNetworkConnectionGetStatus(connection))
    }

    func start() throws(VPNError) {
        // linger = true：退出 EgernBar 后 VPN 照常保持
        guard SCNetworkConnectionStart(connection, nil, true) else { throw .lastSystemError() }
    }

    func stop() throws(VPNError) {
        // forceDisconnect = true：连接通常由 Egern 发起，不强制的话系统会因为“还有别人在用”而不断开
        guard SCNetworkConnectionStop(connection, true) else { throw .lastSystemError() }
    }
}

private extension VPNError {
    static func lastSystemError() -> VPNError {
        let code = SCError()
        return .system(code: code, message: String(cString: SCErrorString(code)))
    }
}

// MARK: - 配置与网络变化监听

private final class StoreObservation {
    private let store: SCDynamicStore

    init?(patterns: [String], queue: DispatchQueue, onEvent: @escaping @Sendable () -> Void) {
        let handler = EventHandler(onEvent)
        var context = SCDynamicStoreContext(
            version: 0, info: handler.pointer,
            retain: { EventHandler.retain($0) }, release: { EventHandler.release($0) }, copyDescription: nil)
        guard let store = SCDynamicStoreCreate(nil, "EgernBar.observer" as CFString, { _, _, info in EventHandler.fire(info) }, &context),
              SCDynamicStoreSetNotificationKeys(store, nil, patterns as CFArray),
              SCDynamicStoreSetDispatchQueue(store, queue) else { return nil }
        self.store = store
    }

    deinit { SCDynamicStoreSetDispatchQueue(store, nil) }
}

// MARK: - C 回调桥接

/// 把 Swift 闭包交给 C 接口保管。retain / release 由系统对象在创建和销毁时调用，不会悬空也不会泄漏。
private final class EventHandler: Sendable {
    private let action: @Sendable () -> Void
    init(_ action: @escaping @Sendable () -> Void) { self.action = action }

    var pointer: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    static func retain(_ info: UnsafeRawPointer) -> UnsafeRawPointer {
        UnsafeRawPointer(Unmanaged<EventHandler>.fromOpaque(info).retain().toOpaque())
    }
    static func release(_ info: UnsafeRawPointer) { Unmanaged<EventHandler>.fromOpaque(info).release() }
    static func fire(_ info: UnsafeMutableRawPointer?) {
        guard let info else { return }
        Unmanaged<EventHandler>.fromOpaque(info).takeUnretainedValue().action()
    }
}
