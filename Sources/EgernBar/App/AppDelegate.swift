import AppKit
import SquirrelIcon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let commandDeadline: Duration = .seconds(8)

    private let system: any VPNSystem
    private var statusItem: NSStatusItem?
    private var shownIcon: StatusIcon?
    private var tracker: CommandTracker?
    private var deadline: Task<Void, Never>?
    private var loginRefresh: Task<Void, Never>?

    private lazy var monitor = TunnelMonitor(system: system) { [weak self] in self?.phaseDidChange($0) }
    private lazy var model: PanelModel = PanelModel(actions: .init(
        toggle: { [weak self] in self?.run($0) },
        openEgern: { [weak self] in
            EgernLauncher.open { [weak self] in self?.model.show($0) }
        },
        toggleLoginItem: { [weak self] in self?.toggleLoginItem() },
        openSettings: { LoginItem.openSystemSettings() },
        quit: { NSApp.terminate(nil) },
        willOpen: { [weak self] in self?.menuWillOpen() }))
    private lazy var statusMenu = StatusMenu(model: model)

    init(system: any VPNSystem = SystemVPN()) {
        self.system = system
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        if let button = item.button { statusMenu.attach(to: button) }
        showIcon(for: .unavailable)

        // 睡眠期间可能错过变化，唤醒后同步一次
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        monitor.start()
        refreshLoginItem()
    }

    @objc private func didWake() { monitor.refresh() }

    /// 面板先用已知状态立即弹出，同时在后台核对一次最新状态
    private func menuWillOpen() {
        monitor.refresh()
        refreshLoginItem()
    }

    // MARK: 状态

    private func phaseDidChange(_ phase: TunnelPhase) {
        model.phase = phase
        showIcon(for: phase)
        if let verdict = tracker?.observe(phase) { settle(verdict) }
    }

    private func showIcon(for phase: TunnelPhase) {
        guard let button = statusItem?.button else { return }
        let content = MenuContent(phase: phase)
        button.setAccessibilityLabel(content.summary)
        guard shownIcon != content.icon else { return }  // 图标没变就不重绘
        shownIcon = content.icon
        button.image = content.icon.makeImage()
    }

    // MARK: 连接与断开

    private func run(_ command: TunnelCommand) {
        tracker = CommandTracker(command)
        deadline?.cancel()
        // 一次性等待，没有轮询。即使面板已关闭，仍能报告无响应的请求。
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: Self.commandDeadline) } catch { return }
            guard !Task.isCancelled, let self, let tracker else { return }
            settle(tracker.verdictAtDeadline)
        }
        monitor.perform(command) { [weak self] error in
            guard let self, tracker?.command == command else { return }
            finishTracking()
            model.show(.requestFailed(command, error))
        }
    }

    private func settle(_ verdict: CommandTracker.Verdict) {
        guard let command = tracker?.command, verdict != .waiting else { return }
        finishTracking()
        if verdict == .failed { model.show(.noEffect(command)) }
    }

    private func finishTracking() {
        tracker = nil
        deadline?.cancel()
        deadline = nil
    }

    // MARK: 开机自动启动

    // 登录项的查询和更改都要跨进程，实测首次可达上百毫秒，因此一律放到后台，避免面板卡顿
    private func refreshLoginItem() {
        guard !model.changingLoginItem else { return }
        loginRefresh?.cancel()
        loginRefresh = Task.detached(priority: .userInitiated) { [weak self] in
            let enabled = LoginItem.isEnabled
            await self?.applyLoginItem(enabled)
        }
    }

    private func toggleLoginItem() {
        loginRefresh?.cancel()  // 旧查询的结果不能覆盖刚修改的状态
        let target = !model.opensAtLogin
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome = LoginItem.setEnabled(target), enabled = LoginItem.isEnabled
            await self?.applyLoginItem(enabled, after: outcome)
        }
    }

    private func applyLoginItem(_ enabled: Bool, after outcome: LoginItem.Outcome? = nil) {
        guard !Task.isCancelled else { return }  // 等到回到主线程才检查，避免旧查询覆盖新状态
        model.updateLoginItem(enabled, after: outcome)
    }
}
