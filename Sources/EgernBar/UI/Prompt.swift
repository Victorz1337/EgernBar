/// 面板内的提示。动作仅描述目标，和底部按钮共用同一条打开路径。
struct Prompt: Equatable, Sendable {
    enum Action: String {
        case openEgern = "打开 Egern"
        case openSettings = "打开系统设置"
    }

    let title: String
    let message: String
    var action: Action? = nil
    var failedCommand: TunnelCommand? = nil

    static func requestFailed(_ command: TunnelCommand, _ error: VPNError) -> Prompt {
        switch error {
        case .serviceMissing:
            Prompt(title: "未检测到 Egern VPN 配置", message: "请打开 Egern 并连接一次。",
                   action: .openEgern, failedCommand: command)
        case .system(let code, let message):
            Prompt(title: command == .connect ? "无法连接 Egern" : "无法断开 Egern",
                   message: "系统拒绝了请求（\(code)）：\(message)", action: .openEgern, failedCommand: command)
        }
    }

    static func noEffect(_ command: TunnelCommand) -> Prompt {
        switch command {
        case .connect:
            Prompt(title: "Egern 没有连接成功", message: "请检查节点和订阅，然后重试。",
                   action: .openEgern, failedCommand: command)
        case .disconnect:
            Prompt(title: "Egern 没有断开", message: "VPN 仍在运行，请手动断开。",
                   action: .openEgern, failedCommand: command)
        }
    }

    static let loginItemNeedsApproval = Prompt(
        title: "需要允许开机自动启动", message: "请在“通用 › 登录项”中允许 EgernBar。", action: .openSettings)

    static func loginItemFailed(_ reason: String) -> Prompt {
        Prompt(title: "无法更改开机自动启动", message: reason, action: .openSettings)
    }
}
