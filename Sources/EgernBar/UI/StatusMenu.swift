import AppKit

/// 菜单栏下拉菜单。
///
/// 计时器只在“菜单正打开、并且已连接”时存在，每秒刷新一次第一行的时长；菜单一关立即销毁。
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    struct Actions {
        var toggle: (TunnelCommand) -> Void
        var openEgern: () -> Void
        var toggleLoginItem: () -> Void
        var quit: () -> Void
        /// 菜单即将打开：同步一次最新状态
        var willOpen: () -> Void
    }

    let menu = NSMenu()
    private let actions: Actions
    private let statusLine = NSMenuItem()
    private let toggle = NSMenuItem()
    private let loginItem = NSMenuItem()

    private var isOpen = false
    private(set) var ticker: Timer?

    var phase: TunnelPhase = .unavailable {
        didSet {
            render()
            updateTicker()
        }
    }

    var opensAtLogin = false {
        didSet { loginItem.state = opensAtLogin ? .on : .off }
    }

    init(actions: Actions) {
        self.actions = actions
        super.init()

        statusLine.isEnabled = false
        configure(toggle, title: "", action: #selector(didToggle), key: "k")
        configure(loginItem, title: "开机自动启动", action: #selector(didToggleLoginItem))
        let open = configure(NSMenuItem(), title: "打开 Egern", action: #selector(didOpenEgern), key: "o")
        let quit = configure(NSMenuItem(), title: "退出 EgernBar", action: #selector(didQuit), key: "q")

        menu.autoenablesItems = false
        menu.delegate = self
        menu.items = [statusLine, toggle, open, .separator(), loginItem, quit]
        render()
    }

    @discardableResult
    private func configure(_ item: NSMenuItem, title: String, action: Selector, key: String = "") -> NSMenuItem {
        item.title = title
        item.action = action
        item.target = self
        item.keyEquivalent = key
        return item
    }

    private func render() {
        let content = MenuContent(phase: phase)
        // 等宽数字，秒数跳动时菜单宽度不会抖
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .regular)
        statusLine.attributedTitle = NSAttributedString(string: content.status, attributes: [.font: font])
        toggle.title = content.toggleTitle
        toggle.isEnabled = content.toggleCommand != nil
    }

    // MARK: 菜单打开与关闭

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        render()
        updateTicker()
        actions.willOpen()
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
        updateTicker()
    }

    private func updateTicker() {
        guard isOpen, case .connected(let since?) = phase else {
            ticker?.invalidate()
            ticker = nil
            return
        }
        guard ticker == nil else { return }
        // 对齐到时长的整秒，避免秒数偶尔停顿或跳两格
        let elapsed = Date().timeIntervalSince(since)
        let timer = Timer(fire: Date(timeIntervalSinceNow: 1 - elapsed + elapsed.rounded(.down)), interval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.render() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)  // common 模式包含菜单展开时的事件跟踪模式
        ticker = timer
    }

    // MARK: 点按

    @objc private func didToggle() {
        guard let command = MenuContent(phase: phase).toggleCommand else { return }
        actions.toggle(command)
    }
    @objc private func didOpenEgern() { actions.openEgern() }
    @objc private func didToggleLoginItem() { actions.toggleLoginItem() }
    @objc private func didQuit() { actions.quit() }
}
