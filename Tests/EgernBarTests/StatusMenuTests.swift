import AppKit
import Testing
@testable import EgernBar

@Suite("菜单行为")
@MainActor
struct StatusMenuTests {
    @MainActor final class Log {
        var commands: [TunnelCommand] = []
        var events: [String] = []
    }

    private func makeMenu() -> (StatusMenu, Log) {
        let log = Log()
        let menu = StatusMenu(actions: .init(
            toggle: { log.commands.append($0) },
            openEgern: { log.events.append("open") },
            toggleLoginItem: { log.events.append("login") },
            quit: { log.events.append("quit") },
            willOpen: { log.events.append("willOpen") }))
        return (menu, log)
    }

    /// 与系统派发菜单点击的方式一致：置灰的菜单项不会触发动作
    private func click(_ menu: StatusMenu, _ index: Int) {
        let item = menu.menu.items[index]
        guard item.isEnabled, let action = item.action else { return }
        NSApplication.shared.sendAction(action, to: item.target, from: item)
    }

    @Test("菜单结构与顺序")
    func layout() {
        let (menu, _) = makeMenu()
        menu.phase = .disconnected
        let items = menu.menu.items
        #expect(items.map { $0.isSeparatorItem ? "—" : $0.title } == ["Egern：未连接", "连接 Egern", "打开 Egern", "—", "开机自动启动", "退出 EgernBar"])
        #expect(items[0].isEnabled == false)
        #expect(items[5].keyEquivalent == "q" && items[5].keyEquivalentModifierMask == .command)
    }

    @Test("计时器只在菜单打开且已连接时存在，关闭后立刻销毁")
    func tickerLifecycle() throws {
        let (menu, log) = makeMenu()
        menu.phase = .connected(since: Date(timeIntervalSinceNow: -60))
        #expect(menu.ticker == nil)

        menu.menuWillOpen(menu.menu)
        let ticker = try #require(menu.ticker)
        #expect(ticker.isValid && ticker.timeInterval == 1)
        #expect(log.events == ["willOpen"])

        menu.menuDidClose(menu.menu)
        #expect(menu.ticker == nil)
        #expect(!ticker.isValid)
    }

    @Test("未连接时打开菜单不需要计时器；打开期间连上了才开始计时，断开即停")
    func tickerFollowsPhase() {
        let (menu, _) = makeMenu()
        menu.phase = .disconnected
        menu.menuWillOpen(menu.menu)
        #expect(menu.ticker == nil)
        menu.phase = .connected(since: Date())
        #expect(menu.ticker != nil)
        menu.phase = .disconnecting
        #expect(menu.ticker == nil)
        menu.menuDidClose(menu.menu)
    }

    @Test("菜单打开期间，时长真的会逐秒更新")
    func tickerUpdatesTitle() async {
        let (menu, _) = makeMenu()
        menu.phase = .connected(since: Date(timeIntervalSinceNow: -10))
        menu.menuWillOpen(menu.menu)
        let before = menu.menu.items[0].title
        #expect(await eventually { menu.menu.items[0].title != before })
        menu.menuDidClose(menu.menu)
    }

    @Test("点按开关发出的是当前文案对应的命令")
    func toggleSendsCommand() {
        let (menu, log) = makeMenu()
        menu.phase = .disconnected
        click(menu, 1)
        menu.phase = .connected(since: nil)
        click(menu, 1)
        menu.phase = .disconnecting
        click(menu, 1)
        #expect(menu.menu.items[1].isEnabled == false)
        #expect(log.commands == [.connect, .disconnect])
    }

    @Test("其他菜单项各司其职，自启默认不勾选")
    func otherItems() {
        let (menu, log) = makeMenu()
        #expect(menu.menu.items[4].state == .off)
        menu.opensAtLogin = true
        #expect(menu.menu.items[4].state == .on)
        click(menu, 2); click(menu, 4); click(menu, 5)
        #expect(log.events == ["open", "login", "quit"])
    }
}
