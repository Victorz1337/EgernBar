import ServiceManagement

/// 开机自动启动。使用系统原生的 SMAppService，不写 LaunchAgent 文件，在“系统设置 › 通用 › 登录项”中可见可管。
enum LoginItem {
    enum Outcome: Equatable {
        case done
        /// 用户曾在系统设置里关掉过，需要在那里重新允许
        case needsApproval
        case failed(String)
    }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ enabled: Bool) -> Outcome {
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            return service.status == .requiresApproval ? .needsApproval : .failed(error.localizedDescription)
        }
        // register() 不报错不代表一定生效，以实际状态为准
        switch service.status {
        case .enabled: return enabled ? .done : .failed("系统仍显示为已开启")
        case .requiresApproval: return enabled ? .needsApproval : .done
        default: return enabled ? .failed("系统没有保留这项设置") : .done
        }
    }

    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// `EgernBar --login-item on|off`：等同于点菜单里的“开机自动启动”，便于脚本调用和卸载前清理
    static func runCommand(_ value: String?) -> Int32 {
        guard let value, ["on", "off"].contains(value) else {
            print("用法：EgernBar --login-item on|off")
            return 64
        }
        let outcome = setEnabled(value == "on")
        print("开机自动启动：\(statusDescription)")
        guard case .failed(let reason) = outcome else { return outcome == .done ? 0 : 1 }
        print("操作失败：\(reason)")
        return 1
    }

    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled: "已开启"
        case .requiresApproval: "需要在系统设置中允许"
        case .notRegistered, .notFound: "未开启"
        @unknown default: "未知"
        }
    }
}
