import SwiftUI
import AppKit
import DesignTokens

/// Frosted glass for panels, cards and controls on immersive scenes.
///
/// - macOS 26 and later use the system's Liquid Glass (`glassEffect`).
/// - Earlier systems use a thin material with a faint white lift and a light top edge.
/// - Reduce Transparency draws the scene's opaque panel colour instead.
/// - Increase Contrast adds a solid border.
struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color?
    var interactive = false
    @Environment(\.sceneStyle) private var scene
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.legacyRendering) private var legacy

    private var increased: Bool { contrast == .increased }

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(solidFill, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(increased ? 0.75 : 0.16), lineWidth: increased ? 1.5 : 1))
        } else if legacy {
            material(content)
        } else {
            modern(content)
        }
    }

    private var solidFill: Color {
        guard let scene else { return Color(nsColor: .controlBackgroundColor) }
        return tint.map { scene.solidPanel.blended(with: $0, fraction: 0.18) } ?? scene.solidPanel
    }

    @ViewBuilder
    private func modern(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            content
                .glassEffect(glass, in: shape)
                .overlay { if increased { shape.strokeBorder(.white.opacity(0.75), lineWidth: 1.5) } }
        } else {
            material(content)
        }
        #else
        material(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(macOS 26, *)
    private var glass: Glass {
        let base = tint.map { Glass.regular.tint($0.opacity(0.4)) } ?? .regular
        return interactive ? base.interactive() : base
    }
    #endif

    private func material(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    // The material alone reads as neutral grey; a breath of the scene's glow ties it to the scene.
                    if let tint { shape.fill(tint.opacity(0.16)) } else if let scene { shape.fill(scene.glow.opacity(0.07)) }
                    shape.fill(Color.white.opacity(GlassTokens.lift * 0.5))
                }
                .shadow(color: .black.opacity(0.28), radius: 16, y: 8)
            }
            .overlay(shape.strokeBorder(edge, lineWidth: increased ? 1.5 : 1))
    }

    private var edge: AnyShapeStyle {
        increased
            ? AnyShapeStyle(Color.white.opacity(0.75))
            : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.08), .white.opacity(0.04)],
                                           startPoint: .top, endPoint: .bottom))
    }
}

extension Color {
    /// Mixes two colours in sRGB, for opaque fallbacks of tinted glass.
    func blended(with other: Color, fraction: Double) -> Color {
        let first = NSColor(self).usingColorSpace(.sRGB) ?? .black
        let second = NSColor(other).usingColorSpace(.sRGB) ?? .black
        return Color(nsColor: first.blended(withFraction: fraction, of: second) ?? first)
    }
}

/// A glass card that brightens and gains a tinted edge on hover.
private struct GlassHoverCard: ViewModifier {
    var tint: Color?
    @Environment(\.sceneStyle) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.glassRadius, style: .continuous)
        content
            .background(shape.fill(.white.opacity(hover ? 0.06 : 0)))
            .glassSurface(in: shape, tint: tint)
            .overlay(shape.strokeBorder((tint ?? scene?.tint ?? .accentColor).opacity(hover ? 0.55 : 0), lineWidth: 1))
            .scaleEffect(hover && !reduceMotion ? 1.01 : 1)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
    }
}

/// A whole card as a button: glass that brightens on hover and dips on press.
struct GlassCardButtonStyle: ButtonStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        GlassCardBody(configuration: configuration, tint: tint)
    }
}

private struct GlassCardBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color?
    @Environment(\.sceneStyle) private var scene
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.glassRadius, style: .continuous)
        configuration.label
            .background(shape.fill(.white.opacity(configuration.isPressed ? 0.1 : hover && isEnabled ? 0.06 : 0)))
            .glassSurface(in: shape, tint: tint, interactive: true)
            .overlay(shape.strokeBorder((tint ?? scene?.tint ?? .accentColor).opacity(hover && isEnabled ? 0.5 : 0), lineWidth: 1))
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
            .animation(reduceMotion ? nil : Motion.hover, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == GlassCardButtonStyle {
    static var glassCard: GlassCardButtonStyle { GlassCardButtonStyle() }
}

extension View {
    /// Glass behind the view in any shape. `interactive` lets Liquid Glass react to the pointer (for controls).
    func glassSurface<S: InsettableShape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive))
    }

    /// A rounded glass panel, the standard container on scenes. Replaces `panel()` on immersive screens.
    func glassPanel(radius: CGFloat = Metrics.glassRadius, tint: Color? = nil) -> some View {
        glassSurface(in: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint)
    }

    /// A glass panel that reacts to hover. Replaces `hoverCard(tint:)` on immersive screens.
    func glassHoverCard(tint: Color? = nil) -> some View {
        modifier(GlassHoverCard(tint: tint))
    }
}

#Preview("Glass surfaces") {
    VStack(spacing: 20) {
        Text("Glass panel").font(.sceneTitle).padding(24).frame(maxWidth: .infinity).glassPanel()
        Button {} label: {
            Text("Glass card button").padding(24).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassCard)
        HStack {
            Button("Glass pill") {}.buttonStyle(.glassPill)
            Button("Prominent") {}.buttonStyle(.glassPillProminent)
            Button("Review Details") {}.buttonStyle(.reviewLink)
        }
    }
    .padding(40)
    .frame(width: 520)
    .immersiveScene(.protection)
}
