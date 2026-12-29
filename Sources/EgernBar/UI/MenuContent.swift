import Foundation
import SquirrelIcon

/// 某个阶段下菜单与图标应该显示什么。纯数据，不依赖界面，便于测试。
struct MenuContent: Equatable {
    /// 自检使用的完整状态，已连接时带时长
    let status: String
    /// 不带时长的简短状态，给旁白（VoiceOver）朗读菜单栏图标用
    let summary: String
    let subtitle: String
    let toggleTitle: String
    /// 点按开关时执行的动作；nil 表示此刻不可点
    let toggleCommand: TunnelCommand?
    let icon: StatusIcon

    init(phase: TunnelPhase, now: Date = Date()) {
        switch phase {
        case .unavailable:
            (subtitle, toggleCommand, icon) = ("未检测到 VPN 配置", nil, .unavailable)
        case .disconnected:
            (subtitle, toggleCommand, icon) = ("未连接", .connect, .disconnected)
        case .connecting:
            // 连接卡住时也能点“断开”来取消
            (subtitle, toggleCommand, icon) = ("连接中…", .disconnect, .transitioning)
        case .connected:
            (subtitle, toggleCommand, icon) = ("已连接", .disconnect, .connected)
        case .disconnecting:
            // 系统在断开完成前会忽略新的连接请求，所以先置灰
            (subtitle, toggleCommand, icon) = ("断开中…", nil, .transitioning)
        }
        toggleTitle = toggleCommand == .disconnect ? "断开 Egern" : "连接 Egern"
        summary = phase == .unavailable ? "未检测到 Egern VPN 配置" : "Egern：\(subtitle)"
        if case .connected(let since?) = phase {
            status = "\(summary) · \(Self.duration(from: since, to: now))"
        } else {
            status = summary
        }
    }

    /// `时:分:秒`，超过一天时小时数继续累加；系统时间被往回调时显示 00:00:00
    static func duration(from start: Date, to end: Date) -> String {
        let seconds = Int(max(0, end.timeIntervalSince(start)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}
