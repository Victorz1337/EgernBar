import AppKit
import SquirrelIcon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 请求发出后，多久没有任何反应就提示用户。只在点过开关后计时一次，不是轮询。
    static let commandDeadline: TimeInterval = 8

    private let system: any VPNSystem
    private var statusItem: NSStatusItem?
    private var shownIcon: StatusIcon?
    private var tracker: CommandTracker?
    private var deadline: Timer?

    private lazy var monitor = TunnelMonitor(system: system) { [weak self] in self?.phaseDidChange($0) }
    private lazy var statusMenu = StatusMenu(actions: .init(
        toggle: { [weak self] in self?.run($0) },
        openEgern: { EgernLauncher.open() },
        toggleLoginItem: { [weak self] in self?.toggleLoginItem() },
        quit: { NSApp.terminate(nil) },
        willOpen: { [weak self] in self?.menuWillOpen() }))

    init(system: any VPNSystem = SystemVPN()) {
        self.system = system
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = statusMenu.menu
        statusItem = item
        showIcon(for: .unavailable)

        // 睡眠期间可能错过变化，唤醒后同步一次
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        monitor.start()
        refreshLoginItem()
    }

    @objc private func didWake() { monitor.refresh() }

    /// 菜单先用已知状态立即弹出，同时在后台核对一次最新状态
    private func menuWillOpen() {
        monitor.refresh()
        refreshLoginItem()
    }

    // MARK: 状态

    private func phaseDidChange(_ phase: TunnelPhase) {
        statusMenu.phase = phase
        showIcon(for: phase)
        if let verdict = tracker?.observe(phase) { settle(verdict, phase: phase) }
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
        deadline?.invalidate()
        deadline = Timer.scheduledTimer(withTimeInterval: Self.commandDeadline, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.deadlineReached() }
        }
        monitor.perform(command) { [weak self] error in
            self?.finishTracking()
            Prompt.requestFailed(command, error).show()
        }
    }

    private func deadlineReached() {
        deadline = nil
        if let tracker { settle(tracker.verdictAtDeadline, phase: statusMenu.phase) }
    }

    private func settle(_ verdict: CommandTracker.Verdict, phase: TunnelPhase) {
        guard let command = tracker?.command, verdict != .waiting else { return }
        finishTracking()
        if verdict == .failed { Prompt.noEffect(command).show() }
    }

    private func finishTracking() {
        tracker = nil
        deadline?.invalidate()
        deadline = nil
    }

    // MARK: 开机自动启动

    // 登录项的查询和更改都要跨进程，实测首次可达上百毫秒，因此一律放到后台，避免菜单卡顿

    private func refreshLoginItem() {
        Task.detached(priority: .userInitiated) { [weak self] in
            let isEnabled = LoginItem.isEnabled
            await self?.showLoginItem(isEnabled)
        }
    }

    private func toggleLoginItem() {
        let target = !statusMenu.opensAtLogin
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome = LoginItem.setEnabled(target), isEnabled = LoginItem.isEnabled
            await self?.showLoginItem(isEnabled, after: outcome)
        }
    }

    private func showLoginItem(_ isEnabled: Bool, after outcome: LoginItem.Outcome = .done) {
        statusMenu.opensAtLogin = isEnabled
        switch outcome {
        case .done: break
        case .needsApproval: Prompt.loginItemNeedsApproval.show()
        case .failed(let reason): Prompt.loginItemFailed(reason).show()
        }
    }
}

// MARK: - 提示文案

extension Prompt {
    static func requestFailed(_ command: TunnelCommand, _ error: VPNError) -> Prompt {
        switch error {
        case .serviceMissing:
            Prompt(title: "未检测到 Egern VPN 配置",
                   message: "请先打开 Egern 并连接一次，系统会自动创建 VPN 配置，之后就可以在菜单栏控制了。",
                   action: ("打开 Egern", { EgernLauncher.open() }))
        case .system(let code, let message):
            Prompt(title: command == .connect ? "无法连接 Egern" : "无法断开 Egern",
                   message: "系统拒绝了这次请求：\(message)（\(code)）。可以打开 Egern 手动操作。",
                   action: ("打开 Egern", { EgernLauncher.open() }))
        }
    }

    static func noEffect(_ command: TunnelCommand) -> Prompt {
        switch command {
        case .connect:
            Prompt(title: "Egern 没有连接成功",
                   message: "请打开 Egern，检查节点和订阅是否可用，然后再试一次。",
                   action: ("打开 Egern", { EgernLauncher.open() }))
        case .disconnect:
            Prompt(title: "Egern 没有断开",
                   message: "断开请求已发出，但 VPN 仍在运行。请打开 Egern 手动断开。",
                   action: ("打开 Egern", { EgernLauncher.open() }))
        }
    }

    static var loginItemNeedsApproval: Prompt {
        Prompt(title: "需要在系统设置中允许",
               message: "请在“系统设置 › 通用 › 登录项”中打开 EgernBar 的开关。",
               action: ("打开系统设置", { LoginItem.openSystemSettings() }))
    }

    static func loginItemFailed(_ reason: String) -> Prompt {
        Prompt(title: "没能更改开机自动启动",
               message: "\(reason)。可以在“系统设置 › 通用 › 登录项”中手动添加或移除 EgernBar。",
               action: ("打开系统设置", { LoginItem.openSystemSettings() }))
    }
}
