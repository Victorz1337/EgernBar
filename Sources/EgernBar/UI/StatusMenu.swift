import AppKit
import SwiftUI

/// 每次展开只取一次锚点。内容增减时只移动下边缘。
struct PanelAnchor {
    static let width: CGFloat = 264
    private let left: CGFloat
    private let top: CGFloat

    init(button: NSRect, visibleFrame: NSRect) {
        left = max(visibleFrame.minX, min((button.midX - Self.width / 2).rounded(), visibleFrame.maxX - Self.width))
        top = min(button.minY, visibleFrame.maxY) - 6
    }

    func frame(height: CGFloat) -> NSRect {
        NSRect(x: left, y: top - height, width: Self.width, height: height)
    }
}

@MainActor
final class StatusMenu: NSObject {
    private let model: PanelModel
    private let showPanel: @MainActor (StatusPanel) -> Bool
    private weak var button: NSStatusBarButton?
    private var panel: StatusPanel?
    private var localMonitor: Any?
    private var globalMonitor: Any?

    init(model: PanelModel, showPanel: @escaping @MainActor (StatusPanel) -> Bool = { panel in
        panel.makeKeyAndOrderFront(nil)
        return panel.isKeyWindow
    }) {
        self.model = model
        self.showPanel = showPanel
        super.init()
        model.visibilityChanged = { [weak self] visible in
            if visible { self?.present() } else { self?.dismiss() }
        }
    }

    func attach(to button: NSStatusBarButton) {
        self.button = button
        button.target = self
        button.action = #selector(togglePanel)
        button.sendAction(on: .leftMouseDown)
    }

    @objc private func togglePanel() {
        if model.isOpen { model.close() } else { model.open() }
    }

    private var buttonFrame: NSRect? {
        guard let button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    // 菜单栏还会把按钮两侧的留白和屏幕顶边交给状态项。
    static func isInStatusItem(_ point: NSPoint, windowFrame: NSRect?) -> Bool {
        windowFrame?.insetBy(dx: -1, dy: -1).contains(point) == true
    }

    private func present() {
        guard let screen = button?.window?.screen ?? NSScreen.main else {
            model.close()  // 没有显示器时保留提示，下一次展开仍然可见
            return
        }
        let visible = screen.visibleFrame
        let anchor = PanelAnchor(button: buttonFrame ?? NSRect(x: visible.midX, y: visible.maxY, width: 0, height: 0),
                                 visibleFrame: visible)
        let panel = StatusPanel(model: model, anchor: anchor)
        self.panel = panel
        observeEvents(for: panel)
        // 系统可能拒绝键盘焦点（例如锁屏时）。此时不留下看似能接收 ⌘Q 的面板。
        guard showPanel(panel) else {
            model.close()
            return
        }
        // 等按钮自己的鼠标跟踪结束后再保持高亮。
        RunLoop.main.perform(inModes: [.default]) { [weak self, weak panel] in
            guard let self, let panel else { return }
            MainActor.assumeIsolated {
                guard self.panel === panel, self.model.isOpen else { return }
                self.button?.highlight(true)
            }
        }
    }

    private func observeEvents(for panel: StatusPanel) {
        NotificationCenter.default.addObserver(self, selector: #selector(panelDidResignKey),
                                               name: NSWindow.didResignKeyNotification, object: panel)
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            guard let self, !Self.isInStatusItem(NSEvent.mouseLocation, windowFrame: button?.window?.frame) else { return }
            model.close()
        }
        // 本地按键在分发到第一响应者之前处理，辅助应用没有主菜单也能用 ⌘ 快捷键。
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                return model.handleKey(event) ? nil : event
            }
            handleMouseDown(event.type, in: event.window)
            return event
        }
    }

    func handleMouseDown(_ type: NSEvent.EventType, in window: NSWindow?) {
        // 图标上的左键按下只交给 togglePanel，避免先被当作外部点击关闭、又被按钮重新打开。
        if let window, window === button?.window, type == .leftMouseDown { return }
        if window !== panel { model.close() }
    }

    @objc private func panelDidResignKey() { model.close() }

    private func dismiss() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: panel)
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        button?.highlight(false)
        panel?.orderOut(nil)
        panel?.contentView = nil  // 关闭后释放 SwiftUI 视图树和加载指示器
        panel = nil
    }
}

extension PanelModel {
    func handleKey(_ event: NSEvent) -> Bool {
        // Dvorak-QWERTY ⌘ 等布局会在按下 Command 时切换字符映射。
        let commandKey = event.modifierFlags.contains(.command) ? event.characters : nil
        let key = commandKey?.isEmpty == false ? commandKey : event.charactersIgnoringModifiers
        return handleKey(key, modifiers: event.modifierFlags, isRepeat: event.isARepeat)
    }

    /// 返回 true 表示该按键已被面板消费。按住快捷键不重复切换。
    func handleKey(_ key: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool = false) -> Bool {
        guard isOpen else { return false }
        let flags = modifiers.intersection([.command, .shift, .control, .option])
        switch (key?.lowercased(), flags) {
        case ("\u{1b}", []): close()
        case ("q", .command): if !isRepeat { quit() }
        default: return false
        }
        return true
    }
}

@MainActor
final class StatusPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    private let anchor: PanelAnchor

    init(model: PanelModel, anchor: PanelAnchor) {
        self.anchor = anchor
        super.init(contentRect: anchor.frame(height: 1), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        animationBehavior = .none
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let host = NSHostingView(rootView: PanelView(model: model) { [weak self] height in
            // 当前布局完成后再改变 AppKit 窗口，防止递归布局导致内容和窗口相差一帧。
            DispatchQueue.main.async { [weak self] in self?.resize(to: height) }
        })
        resize(to: host.fittingSize.height)
        host.sizingOptions = []  // 避免自动尺寸约束在动画中抢先调整窗口
        host.frame = NSRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        contentView = Self.background(embedding: host)
    }

    private func resize(to height: CGFloat) {
        guard height > 0, height.rounded(.up) != frame.height else { return }
        setFrame(anchor.frame(height: height.rounded(.up)), display: false)
        invalidateShadow()
    }

    private static func background(embedding host: NSView) -> NSView {
        // 同时检查编译器和 AppKit SDK 模块版本，兼容新编译器搭配旧 SDK。
        #if compiler(>=6.2) && canImport(AppKit, _version: 2600)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: host.frame)
            glass.style = .regular
            glass.cornerRadius = 16
            glass.contentView = host
            return glass
        }
        #endif
        return FallbackGlassView(embedding: host)
    }
}

final class FallbackGlassView: NSVisualEffectView {
    convenience init(embedding host: NSView) {
        self.init(frame: host.frame)
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        addSubview(host)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateBorder()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }
}
