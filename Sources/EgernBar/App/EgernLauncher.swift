import AppKit

enum EgernLauncher {
    /// 优先按 bundle ID 查找，找不到再看默认安装位置
    static var appURL: URL? {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: EgernApp.bundleID) { return url }
        return FileManager.default.fileExists(atPath: EgernApp.fallbackPath) ? URL(fileURLWithPath: EgernApp.fallbackPath) : nil
    }

    /// 启动 Egern 并切到前台
    @MainActor
    static func open(onFailure: @escaping @MainActor @Sendable (Prompt) -> Void) {
        guard let url = appURL else {
            onFailure(Prompt(title: "没有找到 Egern", message: "请先从 App Store 安装 Egern。"))
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            guard let message = error?.localizedDescription else { return }
            Task { @MainActor in onFailure(Prompt(title: "无法打开 Egern", message: message)) }
        }
    }
}
