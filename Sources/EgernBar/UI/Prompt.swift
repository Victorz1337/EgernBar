import AppKit

/// 出错时的提示框。只在用户主动操作没有成功时出现。
struct Prompt {
    var title: String
    var message: String
    /// 可选的第二个按钮，例如“打开 Egern”
    var action: (title: String, handler: @MainActor () -> Void)?

    @MainActor
    func show() {
        // 经由 RunLoop 而不是主队列弹出，提示框停留期间图标状态才能照常更新；
        // 只在 default 模式执行，菜单正展开或已有提示框时会等它们先关闭。
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated {
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = message
                alert.addButton(withTitle: "好")
                if let action { alert.addButton(withTitle: action.title) }
                NSApp.activate()
                if alert.runModal() == .alertSecondButtonReturn { action?.handler() }
            }
        }
    }
}
