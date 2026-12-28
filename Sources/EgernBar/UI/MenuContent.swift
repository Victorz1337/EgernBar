import Foundation
import SquirrelIcon

/// 某个阶段下菜单与图标应该显示什么。纯数据，不依赖界面，便于测试。
struct MenuContent: Equatable {
    /// 菜单第一行，已连接时带时长
    let status: String
    /// 不带时长的简短状态，给旁白（VoiceOver）朗读菜单栏图标用
    let summary: String
    let toggleTitle: String
    /// 点按开关时执行的动作；nil 表示此刻不可点
    let toggleCommand: TunnelCommand?
    let icon: StatusIcon

    init(phase: TunnelPhase, now: Date = Date()) {
        switch phase {
        case .unavailable:
            summary = "未检测到 Egern VPN 配置"
            (toggleTitle, toggleCommand, icon) = (Self.connectTitle, nil, .unavailable)
        case .disconnected:
            summary = "Egern：未连接"
            (toggleTitle, toggleCommand, icon) = (Self.connectTitle, .connect, .disconnected)
        case .connecting:
            // 连接卡住时也能点“断开”来取消
            summary = "Egern：连接中…"
            (toggleTitle, toggleCommand, icon) = (Self.disconnectTitle, .disconnect, .transitioning)
        case .connected(let since):
            summary = "Egern：已连接"
            (toggleTitle, toggleCommand, icon) = (Self.disconnectTitle, .disconnect, .connected)
            if let since {
                status = "\(summary) · \(Self.duration(from: since, to: now))"
                return
            }
        case .disconnecting:
            // 系统在断开完成前会忽略新的连接请求，所以先置灰
            summary = "Egern：断开中…"
            (toggleTitle, toggleCommand, icon) = (Self.connectTitle, nil, .transitioning)
        }
        status = summary
    }

    private static let connectTitle = "连接 Egern"
    private static let disconnectTitle = "断开 Egern"

    /// `时:分:秒`，超过一天时小时数继续累加；系统时间被往回调时显示 00:00:00
    static func duration(from start: Date, to end: Date) -> String {
        let seconds = Int(max(0, end.timeIntervalSince(start)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}
