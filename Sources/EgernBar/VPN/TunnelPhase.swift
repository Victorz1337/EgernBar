import Foundation
import SystemConfiguration

/// Egern 隧道所处的阶段
enum TunnelPhase: Equatable, Sendable {
    /// 系统里没有 Egern 的 VPN 配置
    case unavailable
    case disconnected
    case connecting
    /// `since` 是系统记录的连接开始时间
    case connected(since: Date?)
    case disconnecting
}

extension TunnelPhase {
    /// 把 `SCNetworkConnection` 的扩展状态翻译成阶段。
    ///
    /// - `details` 每次都由系统守护进程现场给出，其中的 `Status` 最可信。
    /// - `fallback` 来自 `SCNetworkConnectionGetStatus`，它有进程内缓存，刚订阅通知时会先返回错误的“未连接”，只在 `details` 缺失时使用。
    /// - 切换网络时隧道会短暂“重新确认连接”，系统把它也归为 Connecting，这里同样显示为连接中。
    init(details: [String: Any], fallback: @autoclosure () -> SCNetworkConnectionStatus,
         now: Date = Date(), uptime: TimeInterval = Self.systemUptime) {
        let reported = (details["Status"] as? NSNumber).flatMap { SCNetworkConnectionStatus(rawValue: $0.int32Value) }
        switch reported ?? fallback() {
        case .disconnected: self = .disconnected
        case .connecting: self = .connecting
        case .connected: self = .connected(since: Self.connectedSince(details, now: now, uptime: uptime))
        case .disconnecting: self = .disconnecting
        default: self = .unavailable
        }
    }

    /// 从扩展状态里取连接开始时间。
    /// - `LastStatusChangeTime`：变为“已连接”的日期时间，优先使用
    /// - `VPN.ConnectTime`：以开机秒数计（不含睡眠时间），作为兜底换算成日期
    static func connectedSince(_ details: [String: Any], now: Date, uptime: TimeInterval) -> Date? {
        if let date = details["LastStatusChangeTime"] as? Date { return date }
        if let vpn = details["VPN"] as? [String: Any], let seconds = (vpn["ConnectTime"] as? NSNumber)?.doubleValue,
           seconds > 0, seconds <= uptime {
            return Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate - (uptime - seconds)).rounded())
        }
        return nil
    }

    /// 与 `VPN.ConnectTime` 同一时钟的开机秒数
    static var systemUptime: TimeInterval { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
}
