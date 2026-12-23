import SwiftUI
import AppKit

// MARK: - Surfaces

struct Panel: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        content
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.45 : (scheme == .dark ? 0.12 : 0.08))))
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.045), radius: 6, y: 2)
    }
}

/// A card that lifts slightly and gains an accent edge on hover.
struct HoverCard: ViewModifier {
    var tint: Color = .accentColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func body(content: Content) -> some View {
        content
            .modifier(Panel())
            .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(tint.opacity(hover ? 0.45 : 0), lineWidth: 1))
            .scaleEffect(hover && !reduceMotion ? 1.01 : 1)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
    }
}

extension View {
    func panel() -> some View { modifier(Panel()) }
    func hoverCard(tint: Color = .accentColor) -> some View { modifier(HoverCard(tint: tint)) }

    /// Cross-fades between the coarse phases of a module screen without animating every progress tick.
    func phaseTransition(_ phase: ScanPhase) -> some View { modifier(PhaseTransition(key: phase.kind)) }
}

extension View {
    /// Fades and slides the view up when its screen appears. Views with a higher `order` follow a moment later.
    func entrance(_ order: Int) -> some View { modifier(Entrance(order: order)) }
}

private struct Entrance: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    func body(content: Content) -> some View {
        let settled = isShown || reduceMotion
        content
            .opacity(settled ? 1 : 0)
            .offset(y: settled ? 0 : 14)
            .onAppear {
                withAnimation(Motion.appear.delay(Double(order) * 0.07)) { isShown = true }
            }
    }
}

private struct PhaseTransition: ViewModifier {
    let key: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : Motion.phase, value: key)
    }
}

extension ScanPhase {
    var kind: Int {
        switch self { case .intro: 0; case .scanning: 1; case .results: 2; case .working: 3; case .done: 4 }
    }
}

/// Plain card button: a panel that tints on hover and press.
struct ReviewStyle: ButtonStyle {
    var tint: Color = .accentColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(tint.opacity(configuration.isPressed ? 0.16 : hover ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .modifier(Panel())
            .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(tint.opacity(hover ? 0.35 : 0)))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : Motion.hover, value: hover)
            .animation(reduceMotion ? nil : Motion.hover, value: configuration.isPressed)
    }
}

/// Full-window wash in a module's hue behind intro, progress and summary screens.
struct IntroBackdrop: View {
    let hue: Color
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if contrast == .standard && !opaque {
                RadialGradient(colors: [hue.opacity(scheme == .dark ? 0.2 : 0.16), hue.opacity(0.04), .clear],
                               center: UnitPoint(x: 0.5, y: 0.24), startRadius: 0, endRadius: 480)
                LinearGradient(colors: [.clear, hue.opacity(0.05)], startPoint: .center, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// A faint wash in the module's hue behind result headers, fading into the content below.
struct HeaderBackdrop: View {
    let hue: Color
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        Group {
            if contrast == .standard && !opaque {
                LinearGradient(colors: [hue.opacity(0.11), hue.opacity(0.03), .clear], startPoint: .top, endPoint: .bottom)
            } else {
                Color.clear
            }
        }
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}
