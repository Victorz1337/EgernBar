import SwiftUI
import SquirrelIcon

// 显式选用属性包装器，兼容未包含 SwiftUIMacros 的命令行工具。
private typealias ViewState<Value> = SwiftUI.State<Value>

private let panelSpring = Animation.spring(response: 0.32, dampingFraction: 0.86)

struct PanelView: View {
    let model: PanelModel
    let resize: (CGFloat) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var height: CGFloat?

    private var animation: Animation? { reduceMotion ? nil : panelSpring }
    private var insertion: AnyTransition {
        reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let prompt = model.prompt {
                notice(prompt)
                    .padding(.horizontal, 5)
                    .padding(.bottom, 6)
                    .transition(insertion)
            } else if model.phase == .unavailable {
                Text("请打开 Egern 并连接一次以完成配置。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 7)
                    .transition(insertion)
            }
            divider
            row("打开 Egern", symbol: "arrow.up.forward.app", action: { model.launch(.openEgern) }) {
                EmptyView()
            }
            row("开机自动启动", symbol: "sunrise", action: model.toggleLoginItem) {
                if model.changingLoginItem && !reduceMotion {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: model.opensAtLogin ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(model.opensAtLogin ? Color.accentColor : Color.secondary)
                        .font(.system(size: 15))
                }
            }
            .disabled(model.changingLoginItem)
            .accessibilityValue(model.opensAtLogin ? "已开启" : "已关闭")
            divider
            row("退出 EgernBar", symbol: "power", action: model.quit) {
                shortcut("⌘Q")
            }
        }
        .padding(7)
        .frame(width: PanelAnchor.width)
        .fixedSize(horizontal: false, vertical: true)
        .animation(animation, value: model.phase)
        .animation(animation, value: model.prompt)
        // 先测量内容的自然高度，再让窗口跟随同一条弹簧曲线，始终从顶部向下排版。
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { newHeight in
            withAnimation(height == nil ? nil : animation) { height = newHeight.rounded(.up) }
        }
        .modifier(PanelHeight(animatableData: height ?? 0, resize: resize))
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var header: some View {
        let content = model.content
        return HStack(spacing: 10) {
            SquirrelBadge(icon: content.icon).equatable()
            VStack(alignment: .leading, spacing: 2) {
                Text("Egern").font(.system(size: 15, weight: .semibold))
                Text(content.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                if case .connected(.some) = model.phase {
                    DurationLabel(model: model).transition(insertion)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(action: model.toggle) {
                ConnectionSwitch(phase: model.phase, isOn: content.toggleCommand == .disconnect)
            }
            .buttonStyle(PanelButtonStyle(isSwitch: true))
            .disabled(content.toggleCommand == nil)
            .accessibilityLabel(content.toggleTitle)
            .accessibilityValue(content.subtitle)
            .help(content.toggleCommand == nil ? content.summary : content.toggleTitle)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
    }

    private func notice(_ prompt: Prompt) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(prompt.title).fontWeight(.semibold)
                Text(prompt.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(prompt.message)
                if let action = prompt.action {
                    Button(action.rawValue) { model.launch(action) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                }
            }
            Spacer(minLength: 0)
            Button(action: model.dismissPrompt) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("关闭提示")
            .buttonStyle(.plain)
        }
        .font(.system(size: 12))
        .padding(8)
        .background(.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var divider: some View {
        Divider().padding(.horizontal, 7).padding(.vertical, 4)
    }

    private func shortcut(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.secondary).accessibilityHidden(true)
    }

    private func row<Trailing: View>(_ title: String, symbol: String, action: @escaping () -> Void,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 18).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(title)
                Spacer()
                trailing()
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 29)
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelButtonStyle())
    }
}

/// 独立观察秒数，计时更新不会重建整个面板。
private struct DurationLabel: View {
    let model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(model.duration ?? "")
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: false))
            .animation(reduceMotion ? nil : panelSpring, value: model.duration)
    }
}

private struct SquirrelBadge: View, Equatable {
    let icon: StatusIcon

    var body: some View {
        ZStack {
            Circle().fill(icon.isFilled ? Color.green : Color.primary.opacity(0.08))
            Canvas { context, size in
                let color = (icon.isFilled ? Color.white : Color.primary).resolve(in: context.environment).cgColor
                context.withCGContext { cg in
                    // 原图以左下角为原点，直接按徽章尺寸绘制，避免放大菜单栏位图。
                    let scale = size.width / SquirrelGlyph.canvas
                    cg.translateBy(x: 0, y: size.height)
                    cg.scaleBy(x: scale, y: -scale)
                    cg.setFillColor(color)
                    cg.setStrokeColor(color)
                    if icon.isFilled { SquirrelGlyph.fill(in: cg) } else { SquirrelGlyph.outline(in: cg) }
                }
            }
            .frame(width: 22, height: 22)
        }
        .opacity(icon == .transitioning ? 0.65 : icon.opacity)
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
}

private struct ConnectionSwitch: View {
    let phase: TunnelPhase
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(isOn ? Color.green : Color.primary.opacity(0.22))
            .frame(width: 39, height: 23)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    .frame(width: 19, height: 19)
                    .overlay {
                        if phase == .connecting {
                            if reduceMotion {
                                Image(systemName: "ellipsis").foregroundStyle(.gray).font(.caption)
                            } else {
                                ProgressView().controlSize(.mini).environment(\.colorScheme, .light)
                            }
                        }
                    }
                    .offset(x: isOn ? 18 : 2)
            }
            .opacity(isEnabled ? 1 : 0.45)
    }
}

private struct PanelButtonStyle: ButtonStyle {
    var isSwitch = false
    @ViewState private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if !isSwitch {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.primary.opacity(configuration.isPressed ? 0.14 : hovered ? 0.08 : 0))
                }
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? (isSwitch ? 0.89 : 0.98) : 1)
            .animation(reduceMotion ? nil : panelSpring, value: configuration.isPressed)
            .onHover { hovered = $0 }
    }
}

/// 几何回调只给出目标尺寸，借助 Animatable 将动画的中间高度也交给窗口。
private struct PanelHeight: ViewModifier, Animatable {
    var animatableData: CGFloat
    let resize: (CGFloat) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: animatableData.rounded()) { _, height in resize(height) }
    }
}
