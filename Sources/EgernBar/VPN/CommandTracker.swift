/// 盯住一次“连接 / 断开”是否真的生效。
///
/// 系统接口只负责把请求发出去，返回成功不代表已经连上，所以要对照后续状态下结论，不让失败悄悄溜走。
struct CommandTracker: Equatable {
    enum Verdict: Equatable { case waiting, succeeded, failed }

    let command: TunnelCommand
    /// 请求发出后是否已经看到状态开始变化
    private(set) var hasProgress = false

    init(_ command: TunnelCommand) { self.command = command }

    mutating func observe(_ phase: TunnelPhase) -> Verdict {
        switch command {
        case .connect:
            switch phase {
            case .connected: return .succeeded
            case .connecting: hasProgress = true; return .waiting
            case .disconnecting: return .waiting
            case .disconnected, .unavailable: return hasProgress ? .failed : .waiting  // 连了一下又掉回来，才算失败
            }
        case .disconnect:
            switch phase {
            case .disconnected, .unavailable: return .succeeded
            case .disconnecting: hasProgress = true; return .waiting
            case .connecting, .connected: return hasProgress ? .succeeded : .waiting  // 已断开，又被“按需连接”自动拉起
            }
        }
    }

    /// 到了时限：完全没动静算失败；已经在变化就继续等系统给出结果
    var verdictAtDeadline: Verdict { hasProgress ? .waiting : .failed }
}
