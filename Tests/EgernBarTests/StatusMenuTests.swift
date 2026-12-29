import AppKit
import SwiftUI
import Testing
@testable import EgernBar

@Suite("菜单栏面板")
@MainActor
struct StatusMenuTests {
    @MainActor final class Log {
        var commands: [TunnelCommand] = []
        var events: [String] = []
    }

    private func makeModel() -> (PanelModel, Log) {
        let log = Log()
        let model = PanelModel(actions: .init(
            toggle: { log.commands.append($0) },
            openEgern: { log.events.append("open") },
            toggleLoginItem: { log.events.append("login") },
            openSettings: { log.events.append("settings") },
            quit: { log.events.append("quit") },
            willOpen: { log.events.append("willOpen") }))
        model.visibilityChanged = { log.events.append($0 ? "present" : "dismiss") }
        return (model, log)
    }

    @Test("只在面板打开且已连接、有起点时计时，关闭后立即销毁")
    func tickerLifecycle() throws {
        let (model, log) = makeModel()
        model.phase = .connected(since: Date(timeIntervalSinceNow: -60))
        #expect(model.ticker == nil && model.duration == nil)

        model.open()
        let ticker = try #require(model.ticker)
        #expect(ticker.isValid && ticker.timeInterval == 1)
        #expect(model.duration != nil)
        model.open()
        #expect(model.ticker === ticker)
        #expect(log.events == ["willOpen", "present"])

        model.close()
        model.close()
        #expect(model.ticker == nil && model.duration == nil)
        #expect(!ticker.isValid)
        #expect(log.events == ["willOpen", "present", "dismiss"])
    }

    @Test("阶段变化立即启停计时，更正连接时间后重新对齐到下一整秒")
    func tickerFollowsPhase() throws {
        let (model, _) = makeModel()
        model.open()
        defer { model.close() }
        for phase in [TunnelPhase.disconnected, .connecting, .connected(since: nil)] {
            model.phase = phase
            #expect(model.ticker == nil && model.duration == nil)
        }
        let start = Date(timeIntervalSinceNow: -10.25)
        model.phase = .connected(since: start)
        let original = try #require(model.ticker)
        let offset = original.fireDate.timeIntervalSince(start)
        #expect(abs(offset - offset.rounded()) < 0.001)
        model.phase = .connected(since: start)
        #expect(model.ticker === original)
        let corrected = start.addingTimeInterval(-60.1)
        model.phase = .connected(since: corrected)
        let updated = try #require(model.ticker)
        #expect(!original.isValid && updated.isValid)
        #expect(model.duration == MenuContent.duration(from: corrected, to: Date()))
        model.phase = .disconnecting
        #expect(!updated.isValid && model.ticker == nil && model.duration == nil)
    }

    @Test("面板打开期间，时长逐秒刷新")
    func tickerUpdatesDuration() async throws {
        let (model, _) = makeModel()
        model.phase = .connected(since: Date(timeIntervalSinceNow: -10))
        model.open()
        defer { model.close() }
        let before = try #require(model.duration)
        #expect(await eventually { model.duration != before })
        #expect(model.ticker?.isValid == true)
    }

    @Test("开关与当前阶段一致，连接中可取消，断开中与不可用时禁用")
    func toggleSendsCommand() {
        let (model, log) = makeModel()
        model.open()
        defer { model.close() }
        for phase in [TunnelPhase.unavailable, .disconnected, .connecting, .connected(since: nil), .disconnecting] {
            model.phase = phase
            model.toggle()
        }
        #expect(log.commands == [.connect, .disconnect, .disconnect])
        #expect(model.isOpen)
    }

    @Test("关闭后异步失败会重新展开，替换错误不重复打开，关闭提示不关闭面板")
    func prompts() {
        let (model, log) = makeModel()
        model.phase = .disconnected
        model.open()
        model.toggle()
        model.close()
        model.show(.noEffect(.connect))
        #expect(model.isOpen)
        #expect(model.prompt?.action == .openEgern)
        let refusal = Prompt.requestFailed(.disconnect, .system(code: 3, message: "系统错误"))
        model.show(refusal)
        #expect(model.prompt == refusal)
        #expect(log.events == ["willOpen", "present", "dismiss", "willOpen", "present"])
        model.dismissPrompt()
        #expect(model.prompt == nil && model.isOpen)
        model.close()
    }

    @Test("再次切换和成功连接都会清除旧提示，禁用的开关不会误清")
    func clearPrompt() {
        let (model, _) = makeModel()
        model.show(.requestFailed(.connect, .serviceMissing))
        defer { model.close() }
        model.toggle()
        #expect(model.prompt != nil)
        model.phase = .disconnected
        model.toggle()
        #expect(model.prompt == nil)
        model.show(.noEffect(.connect))
        model.phase = .connected(since: nil)
        #expect(model.prompt == nil)
        model.show(.noEffect(.disconnect))
        model.phase = .connected(since: Date())
        #expect(model.prompt != nil)
    }

    @Test("断开迟到成功只清除断开失败提示", arguments: [TunnelPhase.disconnected, .unavailable])
    func lateDisconnect(_ finalPhase: TunnelPhase) {
        let (model, _) = makeModel()
        defer { model.close() }
        for failure in [Prompt.noEffect(.disconnect), .requestFailed(.disconnect, .system(code: 3, message: "失败"))] {
            model.phase = .connected(since: nil)
            model.show(failure)
            model.phase = .disconnecting
            #expect(model.prompt == failure)
            model.phase = finalPhase
            #expect(model.prompt == nil && model.isOpen)
        }
        for unrelated in [Prompt.loginItemNeedsApproval, .noEffect(.connect)] {
            model.phase = .disconnecting
            model.show(unrelated)
            model.phase = finalPhase
            #expect(model.prompt == unrelated)
        }
    }

    @Test("自启留在面板内，等待时不重复提交，授权与失败提供系统设置入口")
    func loginItem() {
        let (model, log) = makeModel()
        model.open()
        #expect(!model.opensAtLogin)
        model.toggleLoginItem()
        model.toggleLoginItem()
        #expect(model.changingLoginItem && model.isOpen)
        #expect(log.events == ["willOpen", "present", "login"])
        model.updateLoginItem(true, after: .done)
        #expect(model.opensAtLogin && !model.changingLoginItem && model.isOpen)
        model.toggleLoginItem()
        model.close()
        model.updateLoginItem(false, after: .needsApproval)
        #expect(model.isOpen && !model.opensAtLogin)
        #expect(model.prompt == .loginItemNeedsApproval)
        model.toggleLoginItem()
        #expect(model.prompt == nil)
        model.updateLoginItem(false, after: .failed("失败"))
        #expect(model.prompt?.action == .openSettings)
        model.launch(.openSettings)
        #expect(!model.isOpen && model.prompt == nil)
        #expect(log.events.suffix(2) == ["dismiss", "settings"])
    }

    @Test("快捷键只保留退出与 Esc，展开时有效，忽略组合键与重复按下")
    func shortcuts() {
        let (model, log) = makeModel()
        #expect(!model.handleKey("q", modifiers: .command))
        model.open()
        model.phase = .disconnected
        #expect(!model.handleKey("k", modifiers: .command))
        #expect(!model.handleKey("o", modifiers: .command))
        #expect(!model.handleKey("q", modifiers: [.command, .shift]))
        #expect(!model.handleKey("q", modifiers: [.command, .option]))
        #expect(!model.handleKey("q", modifiers: []))
        #expect(model.handleKey("q", modifiers: .command, isRepeat: true))
        #expect(log.commands.isEmpty && log.events == ["willOpen", "present"])
        #expect(model.handleKey("\u{1b}", modifiers: []))
        #expect(!model.isOpen)
        model.open()
        #expect(model.handleKey("Q", modifiers: [.command, .capsLock]))
        #expect(log.events.suffix(2) == ["dismiss", "quit"])
    }

    @Test("Command 优先使用当前布局的组合字符，空字符和 Esc 使用忽略修饰键的字符")
    func keyboardLayouts() throws {
        let app = NSApplication.shared
        let (model, log) = makeModel()
        model.phase = .disconnected
        var windowNumber = 0
        let menu = StatusMenu(model: model) {
            windowNumber = $0.windowNumber
            return true
        }
        defer { withExtendedLifetime(menu) { model.close() } }
        func send(_ characters: String, ignoringModifiers: String, flags: NSEvent.ModifierFlags = .command) throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                     timestamp: 0, windowNumber: windowNumber, context: nil,
                                                     characters: characters, charactersIgnoringModifiers: ignoringModifiers,
                                                     isARepeat: false, keyCode: 0))
            app.sendEvent(event)  // 仅在测试进程内分发，经过面板的本地事件监听器
        }
        model.open()
        try send("k", ignoringModifiers: "л")
        try send("o", ignoringModifiers: "щ")
        #expect(log.commands.isEmpty && model.isOpen)
        try send("q", ignoringModifiers: "'")
        #expect(log.events.last == "quit" && !model.isOpen)
        model.open()
        try send("", ignoringModifiers: "q")
        #expect(log.events.last == "quit" && !model.isOpen)
        model.open()
        try send("x", ignoringModifiers: "\u{1b}", flags: [])
        #expect(!model.isOpen)
    }

    @Test("状态项热区包括图标两侧的留白和屏幕顶边")
    func statusItemBounds() {
        let frame = NSRect(x: 100, y: 880, width: 38, height: 33)
        let button = NSRect(x: 108, y: 886, width: 22, height: 22)
        #expect(StatusMenu.isInStatusItem(NSPoint(x: button.midX, y: button.midY), windowFrame: frame))
        for point in [NSPoint(x: frame.minX + 1, y: frame.midY), NSPoint(x: frame.maxX - 1, y: frame.midY),
                      NSPoint(x: frame.midX, y: frame.maxY)] {
            #expect(!button.contains(point))
            #expect(StatusMenu.isInStatusItem(point, windowFrame: frame))
        }
        #expect(!StatusMenu.isInStatusItem(NSPoint(x: frame.minX - 2, y: frame.midY), windowFrame: frame))
        #expect(!StatusMenu.isInStatusItem(NSPoint(x: frame.midX, y: frame.minY - 2), windowFrame: frame))
        #expect(!StatusMenu.isInStatusItem(.zero, windowFrame: nil))
    }

    @Test("第二次点击图标只关闭一次，外部点击直接关闭")
    func statusButtonClick() throws {
        let app = NSApplication.shared
        let (model, log) = makeModel()
        let visibility = model.visibilityChanged
        let menu = StatusMenu(model: model)
        model.visibilityChanged = visibility  // 只记录显隐，不激活应用或触碰真实菜单栏
        let rect = NSRect(x: 0, y: 0, width: 24, height: 24)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: true)
        let button = NSStatusBarButton(frame: rect)
        window.contentView = button
        menu.attach(to: button)
        let action = try #require(button.action)
        app.sendAction(action, to: button.target, from: button)
        #expect(model.isOpen)
        menu.handleMouseDown(.leftMouseDown, in: window)
        app.sendAction(action, to: button.target, from: button)
        #expect(!model.isOpen)
        #expect(log.events == ["willOpen", "present", "dismiss"])
        model.open()
        let other = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: true)
        menu.handleMouseDown(.leftMouseDown, in: other)
        #expect(!model.isOpen)
    }

    @Test("面板不激活应用，只有当前面板失去键盘焦点才关闭")
    func resignKey() throws {
        _ = NSApplication.shared
        let (model, _) = makeModel()
        var presented: StatusPanel?
        let menu = StatusMenu(model: model) {
            presented = $0
            return true  // 不显示窗口或抢占键盘
        }
        defer { withExtendedLifetime(menu) { model.close() } }
        model.open()
        let first = try #require(presented)
        #expect(first.styleMask.contains(.nonactivatingPanel))
        #expect(!first.isVisible && model.isOpen)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: first)
        #expect(!model.isOpen && first.contentView == nil)
        model.open()
        let second = try #require(presented)
        #expect(first !== second)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: first)
        #expect(model.isOpen)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: second)
        #expect(!model.isOpen)
    }

    @Test("拿不到键盘焦点时收起面板并保留提示")
    func refusedKey() {
        _ = NSApplication.shared
        let (model, log) = makeModel()
        let menu = StatusMenu(model: model) { _ in false }
        withExtendedLifetime(menu) {
            model.show(.loginItemNeedsApproval)
            #expect(!model.isOpen && model.prompt == .loginItemNeedsApproval)
            #expect(!model.handleKey("q", modifiers: .command))
            #expect(log.events == ["willOpen"])
        }
    }

    @Test("鼠标跟踪结束才保持图标高亮，提前关闭不会留下高亮")
    func statusItemHighlight() throws {
        _ = NSApplication.shared
        let (model, _) = makeModel()
        let menu = StatusMenu(model: model) { _ in true }
        let button = NSStatusBarButton(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        let cell = try #require(button.cell)
        menu.attach(to: button)
        withExtendedLifetime(menu) {
            model.open()
            _ = RunLoop.main.run(mode: .eventTracking, before: Date(timeIntervalSinceNow: 0.01))
            #expect(!cell.isHighlighted)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            #expect(cell.isHighlighted)
            model.close()
            #expect(!cell.isHighlighted)

            model.open()
            model.close()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            #expect(!cell.isHighlighted)
        }
    }

    @Test("后备毛玻璃边框跟随窗口外观变化")
    func fallbackBorder() throws {
        _ = NSApplication.shared
        let frame = NSRect(x: 0, y: 0, width: 264, height: 170)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let light = try #require(NSAppearance(named: .aqua))
        let dark = try #require(NSAppearance(named: .darkAqua))
        window.appearance = light
        let glass = FallbackGlassView(embedding: NSView(frame: frame))
        window.contentView = glass
        let initial = try #require(glass.layer?.borderColor)
        #expect(glass.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua)
        glass.effectiveAppearance.performAsCurrentDrawingAppearance { #expect(initial == NSColor.separatorColor.cgColor) }
        window.appearance = dark
        let changed = try #require(glass.layer?.borderColor)
        #expect(glass.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        glass.effectiveAppearance.performAsCurrentDrawingAppearance { #expect(changed == NSColor.separatorColor.cgColor) }
        #expect(changed != initial)
        window.appearance = light
        #expect(glass.layer?.borderColor == initial)
    }

    @Test("按图标所在屏幕定位，左右均不越界，变高只移动下边缘")
    func placement() {
        let screen = NSRect(x: -1440, y: 50, width: 1440, height: 850)
        let button = NSRect(x: -700, y: 900, width: 24, height: 24)
        let anchor = PanelAnchor(button: button, visibleFrame: screen)
        let frame = anchor.frame(height: 180)
        #expect(frame.width == 264)
        #expect(frame.midX == button.midX)
        #expect(frame.maxY == button.minY - 6)
        #expect(anchor.frame(height: 277).maxY == frame.maxY)
        let right = PanelAnchor(button: button.offsetBy(dx: 675, dy: 2), visibleFrame: screen)
        #expect(right.frame(height: 180).maxX == screen.maxX)
        #expect(right.frame(height: 180).maxY == screen.maxY - 6)
        let left = PanelAnchor(button: button.offsetBy(dx: -740, dy: 0), visibleFrame: screen)
        #expect(left.frame(height: 180).minX == screen.minX)
    }

    private func hostingView(in panel: StatusPanel) throws -> NSHostingView<PanelView> {
        #if compiler(>=6.2) && canImport(AppKit, _version: 2600)
        if #available(macOS 26.0, *) {
            let glass = try #require(panel.contentView as? NSGlassEffectView)
            #expect(glass.cornerRadius == 16)
            return try #require(glass.contentView as? NSHostingView<PanelView>)
        }
        #endif
        let glass = try #require(panel.contentView as? FallbackGlassView)
        #expect(glass.material == .popover)
        return try #require(glass.subviews.compactMap { $0 as? NSHostingView<PanelView> }.first)
    }

    @Test("原生面板可接收键盘，提示条伸缩时窗口与内容同步且顶部不动")
    func nativePanel() async throws {
        _ = NSApplication.shared
        let (model, _) = makeModel()
        model.phase = .disconnected
        model.open()
        defer { model.close() }
        let anchor = PanelAnchor(button: NSRect(x: 500, y: 600, width: 24, height: 24),
                                 visibleFrame: NSRect(x: 0, y: 0, width: 1000, height: 600))
        let panel = StatusPanel(model: model, anchor: anchor)
        #expect(panel.canBecomeKey && !panel.isOpaque && panel.hasShadow)
        #expect(panel.frame.height > 150 && panel.frame.height < 210)
        #expect(panel.frame == anchor.frame(height: panel.frame.height))
        let initial = panel.frame
        let host = try hostingView(in: panel)
        panel.contentView?.layoutSubtreeIfNeeded()
        #expect(panel.contentView?.frame.size == initial.size)
        #expect(host.frame.size == initial.size)
        model.show(.noEffect(.connect))
        #expect(await eventually {
            panel.contentView?.layoutSubtreeIfNeeded()
            return panel.frame.height > initial.height + 40
        })
        #expect(panel.frame.maxY == initial.maxY)
        #expect(panel.contentView?.frame.size == panel.frame.size)
        #expect(host.frame.size == panel.frame.size)
        model.dismissPrompt()
        #expect(await eventually {
            panel.contentView?.layoutSubtreeIfNeeded()
            return panel.frame == initial && panel.contentView?.frame.size == initial.size
        })
        #expect(host.frame.size == initial.size)
    }
}
