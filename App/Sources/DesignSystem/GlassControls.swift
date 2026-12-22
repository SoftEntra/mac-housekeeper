import SwiftUI
import AppKit

// MARK: - Pill buttons

/// Capsule button for scenes. The plain style is glass; the prominent one is filled with the scene's accent.
/// Its size follows `controlSize`.
struct GlassPillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        GlassPillBody(configuration: configuration, prominent: prominent)
    }
}

private struct GlassPillBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @Environment(\.sceneStyle) private var scene
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hover = false

    var body: some View {
        let shape = Capsule()
        let label = configuration.label
            .font(font.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, metrics.horizontal)
            .frame(minHeight: metrics.height)
            .background(shape.fill(.white.opacity(configuration.isPressed ? 0.12 : hover && isEnabled ? 0.08 : 0)))
        surface(label, shape: shape)
            .overlay { if contrast == .increased && prominent { shape.strokeBorder(.white, lineWidth: 1.5) } }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
            .animation(reduceMotion ? nil : Motion.hover, value: configuration.isPressed)
    }

    /// The prominent fill is the accent's darker end with a faint sheen, so its label keeps 4.5:1 at body sizes.
    @ViewBuilder
    private func surface(_ content: some View, shape: Capsule) -> some View {
        if prominent {
            let style = scene ?? SceneStyle(.smartCare)
            content.background {
                shape.fill(style.accentBottom)
                    .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0)], startPoint: .top, endPoint: .center)))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: style.accentBottom.opacity(0.45), radius: 8, y: 3)
            }
        } else {
            content.glassSurface(in: shape, interactive: true)
        }
    }

    private var font: Font {
        switch controlSize {
        case .mini, .small: .caption
        case .large: .body
        case .extraLarge: .title3
        default: .callout
        }
    }

    private var metrics: (horizontal: CGFloat, height: CGFloat) {
        switch controlSize {
        case .mini, .small: (10, 22)
        case .large: (18, 34)
        case .extraLarge: (22, 42)
        default: (14, 28)
        }
    }
}

/// Text link with a chevron, for "Review Details" next to the primary button.
struct ReviewLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ReviewLinkBody(configuration: configuration)
    }
}

private struct ReviewLinkBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    var body: some View {
        HStack(spacing: 4) {
            configuration.label
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .offset(x: hover && !reduceMotion ? 2 : 0)
                .accessibilityHidden(true)
        }
        .fontWeight(.semibold)
        .foregroundStyle(hover && isEnabled ? AnyShapeStyle(.scenePrimary) : AnyShapeStyle(.sceneSecondary))
        .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.45)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : Motion.hover, value: hover)
    }
}

extension ButtonStyle where Self == GlassPillButtonStyle {
    static var glassPill: GlassPillButtonStyle { GlassPillButtonStyle() }
    static var glassPillProminent: GlassPillButtonStyle { GlassPillButtonStyle(prominent: true) }
}

extension ButtonStyle where Self == ReviewLinkButtonStyle {
    static var reviewLink: ReviewLinkButtonStyle { ReviewLinkButtonStyle() }
}

// MARK: - Tab strip

/// Glass segmented control for switching between the tools of an area. Tab focuses it, ← and → move the
/// selection, and VoiceOver sees a segmented picker.
struct GlassTabStrip<Value: Hashable>: View {
    struct Item: Identifiable {
        let value: Value
        let title: String
        var symbol: String?
        var id: Value { value }
    }

    @Binding var selection: Value
    let items: [Item]
    var label = "Tool"
    @Namespace private var namespace
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { segment($0) }
        }
        .padding(3)
        .glassSurface(in: Capsule())
        .overlay {
            if focused {
                Capsule().strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2.5).padding(-3)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .left: move(by: -1)
            case .right: move(by: 1)
            default: break
            }
        }
        .accessibilityRepresentation {
            Picker(label, selection: $selection) {
                ForEach(items) { Text($0.title).tag($0.value) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func segment(_ item: Item) -> some View {
        let selected = item.value == selection
        return HStack(spacing: 5) {
            if let symbol = item.symbol { Image(systemName: symbol).imageScale(.small) }
            Text(item.title)
        }
        .font(.callout.weight(selected ? .semibold : .medium))
        .foregroundStyle(selected ? AnyShapeStyle(.scenePrimary) : AnyShapeStyle(.sceneSecondary))
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background {
            if selected {
                Capsule()
                    .fill(.white.opacity(0.16))
                    .overlay(Capsule().strokeBorder(.white.opacity(contrast == .increased ? 0.8 : 0.22)))
                    .matchedGeometryEffect(id: "selection", in: namespace)
            }
        }
        .contentShape(Capsule())
        .onTapGesture { select(item.value) }
    }

    private func move(by delta: Int) {
        guard let index = items.firstIndex(where: { $0.value == selection }) else { return }
        select(items[min(max(index + delta, 0), items.count - 1)].value)
    }

    private func select(_ value: Value) {
        withAnimation(reduceMotion ? nil : Motion.snappy) { selection = value }
    }
}

// MARK: - Checkbox

/// Tri-state checkbox for scenes: frosted when off, filled with the scene's accent when on. Replaces
/// `TriStateToggle` on immersive screens.
struct GlassCheckbox: View {
    /// nil = mixed.
    let state: Bool?
    var label = "Include"
    let action: () -> Void
    @Environment(\.sceneStyle) private var scene
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            let on = state != false
            let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
            ZStack {
                if on {
                    shape.fill((scene ?? SceneStyle(.smartCare)).accentBottom)
                    shape.strokeBorder(.white.opacity(contrast == .increased ? 0.9 : 0.3), lineWidth: contrast == .increased ? 1.2 : 0.5)
                    Image(systemName: state == nil ? "minus" : "checkmark")
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(.white)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    shape.fill(.white.opacity(hover && isEnabled ? 0.14 : 0.08))
                    shape.strokeBorder(.white.opacity(contrast == .increased ? 0.9 : hover && isEnabled ? 0.72 : 0.5), lineWidth: 1.2)
                }
            }
            .frame(width: 18, height: 18)
            .opacity(isEnabled ? 1 : 0.4)
            .padding(4)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : Motion.snappy, value: state)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(label)
        .accessibilityValue(state == true ? "Selected" : (state == nil ? "Partially selected" : "Not selected"))
        .accessibilityAddTraits(.isToggle)
    }
}
