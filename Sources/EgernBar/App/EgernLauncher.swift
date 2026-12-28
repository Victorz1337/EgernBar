import AppKit

enum EgernLauncher {
    /// 优先按 bundle ID 查找，找不到再看默认安装位置
    static var appURL: URL? {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: EgernApp.bundleID) { return url }
        return FileManager.default.fileExists(atPath: EgernApp.fallbackPath) ? URL(fileURLWithPath: EgernApp.fallbackPath) : nil
    }

    /// 启动 Egern 并切到前台
    @MainActor
    static func open() {
        guard let url = appURL else {
            Prompt(title: "没有找到 Egern", message: "请先从 App Store 安装 Egern。").show()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            guard let message = error?.localizedDescription else { return }
            Task { @MainActor in Prompt(title: "无法打开 Egern", message: message).show() }
        }
    }
}
