import Foundation
import Observation

/// 面板的状态与操作入口。按钮和快捷键始终按最新阶段派发命令。
@MainActor @Observable
final class PanelModel {
    struct Actions {
        var toggle: (TunnelCommand) -> Void
        var openEgern: () -> Void
        var toggleLoginItem: () -> Void
        var openSettings: () -> Void
        var quit: () -> Void
        var willOpen: () -> Void
    }

    private let actions: Actions
    @ObservationIgnored var visibilityChanged: ((Bool) -> Void)?
    @ObservationIgnored private(set) var ticker: Timer?
    private(set) var isOpen = false
    private(set) var prompt: Prompt?
    private(set) var duration: String?
    private(set) var opensAtLogin = false
    private(set) var changingLoginItem = false

    var phase: TunnelPhase = .unavailable {
        didSet {
            guard phase != oldValue else { return }
            // 请求超时后仍可能成功，只撤下对应操作的错误提示。
            switch (phase, prompt?.failedCommand) {
            case (.connected, .connect), (.disconnected, .disconnect), (.unavailable, .disconnect):
                dismissPrompt()
            default: break
            }
            updateTicker()
        }
    }

    var content: MenuContent { MenuContent(phase: phase) }

    init(actions: Actions) {
        self.actions = actions
    }

    func open() {
        guard !isOpen else { return }
        isOpen = true
        actions.willOpen()
        updateTicker()
        visibilityChanged?(true)
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        updateTicker()
        visibilityChanged?(false)
    }

    func show(_ prompt: Prompt) {
        self.prompt = prompt
        open()  // 异步失败可能晚于面板关闭
    }

    func dismissPrompt() {
        prompt = nil
    }

    func toggle() {
        guard let command = content.toggleCommand else { return }
        dismissPrompt()
        actions.toggle(command)
    }

    func launch(_ action: Prompt.Action) {
        dismissPrompt()
        close()
        switch action {
        case .openEgern: actions.openEgern()
        case .openSettings: actions.openSettings()
        }
    }

    func quit() {
        close()
        actions.quit()
    }

    func toggleLoginItem() {
        guard !changingLoginItem else { return }
        changingLoginItem = true
        if prompt?.action == .openSettings { dismissPrompt() }
        actions.toggleLoginItem()
    }

    func updateLoginItem(_ enabled: Bool, after outcome: LoginItem.Outcome? = nil) {
        opensAtLogin = enabled
        guard let outcome else { return }
        changingLoginItem = false
        switch outcome {
        case .done: break
        case .needsApproval: show(.loginItemNeedsApproval)
        case .failed(let reason): show(.loginItemFailed(reason))
        }
    }

    private func updateTicker() {
        ticker?.invalidate()
        ticker = nil
        guard isOpen, case .connected(let since?) = phase else {
            duration = nil
            return
        }
        let now = Date()
        duration = MenuContent.duration(from: since, to: now)
        // 对齐到下一次时长进位。若系统更正连接时间，也按新起点重新对齐。
        let next = since.addingTimeInterval(now.timeIntervalSince(since).rounded(.down) + 1)
        let timer = Timer(fire: next, interval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.duration = MenuContent.duration(from: since, to: Date())
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }
}
