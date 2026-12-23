import SwiftUI
import AppKit
import DesignTokens

/// The signature circular primary button of scan screens: *Scan* → a progress ring with *Stop* → *Clean*.
///
/// - Idle, the button breathes a soft glow in the scene's colour. It grows on hover and springs down on press.
/// - Running, a ring around it shows progress (or spins while the amount of work is unknown) and the button stops the task.
/// - Return triggers it when ready (if it is the default action) and Esc stops a running task.
/// - VoiceOver reads the title, or "Stop" with the progress while running.
/// - Reduce Motion removes the breathing, scaling and spinning. Increase Contrast adds a solid edge.
struct HeroActionButton: View {
    enum Phase: Equatable {
        case ready
        /// `progress` from 0 to 1, or nil while the amount of work is unknown.
        case running(progress: Double?)
    }

    let title: String
    var phase: Phase = .ready
    var stopTitle = "Stop"
    var size: CGFloat = Metrics.heroButton
    /// Shown above the title while the button is ready.
    var symbol: String?
    /// The Checkup screen's look: a blue to violet disk inside a bright ring.
    var isProminent = false
    /// Whether Return triggers the button. A window can have only one default action.
    var isDefaultAction = true
    let action: () -> Void
    /// Stops the running task. Without it the button is disabled while running.
    var stop: (() -> Void)?

    @Environment(\.sceneStyle) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Counts pointer entries, to bounce the symbol on each.
    @State private var hovers = 0

    private var isRunning: Bool {
        switch phase { case .ready: false; case .running: true }
    }

    private var progress: Double? {
        switch phase { case .ready: nil; case let .running(progress): progress.map { min(max($0, 0), 1) } }
    }

    var body: some View {
        Button {
            if isRunning { stop?() } else { action() }
        } label: {
            label
        }
        .buttonStyle(HeroButtonStyle(size: size, style: scene ?? SceneStyle(.smartCare), isRunning: isRunning, progress: progress,
                                     isProminent: isProminent))
        .onHover { if $0, !reduceMotion { hovers += 1 } }
        .keyboardShortcut(shortcut)
        .disabled(isRunning && stop == nil)
        .accessibilityLabel(isRunning ? stopTitle : title)
        .accessibilityValue(isRunning ? progressDescription : "")
    }

    private var shortcut: KeyboardShortcut? {
        if isRunning { return stop == nil ? nil : .cancelAction }
        return isDefaultAction ? .defaultAction : nil
    }

    private var progressDescription: String {
        guard let progress else { return "In progress" }
        return "\(Int((progress * 100).rounded())) percent"
    }

    private var label: some View {
        VStack(spacing: 1) {
            if let symbol, !isRunning {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.2, weight: .semibold))
                    .symbolEffect(.bounce, value: hovers)
                    .padding(.bottom, size * 0.035)
            }
            Text(isRunning ? stopTitle : title)
                .font(.system(size: size * (symbol == nil ? 0.19 : 0.15), weight: .semibold, design: .rounded))
            if isRunning, let progress {
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: size * 0.12, weight: .medium, design: .rounded).monospacedDigit())
                    .opacity(0.85)
                    .contentTransition(.numericText())
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: size * 0.8)
    }
}

private struct HeroButtonStyle: ButtonStyle {
    let size: CGFloat
    let style: SceneStyle
    let isRunning: Bool
    let progress: Double?
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        HeroButtonBody(configuration: configuration, size: size, style: style, isRunning: isRunning, progress: progress,
                       isProminent: isProminent)
    }
}

private struct HeroButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat
    let style: SceneStyle
    let isRunning: Bool
    let progress: Double?
    let isProminent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hover = false

    private var lineWidth: CGFloat { max(4, size * 0.055) }
    private var ringDiameter: CGFloat { size * 1.24 }
    private var outer: CGFloat { ringDiameter + lineWidth }

    var body: some View {
        ZStack {
            glow
            if isRunning {
                ring.transition(.scale(scale: 0.86).combined(with: .opacity))
            } else if isProminent {
                halo
            }
            disk
            configuration.label
        }
        .frame(width: outer, height: outer)
        .contentShape(.interaction, Circle())
        .contentShape(.focusEffect, Circle().inset(by: (outer - size) / 2 - 4))
        .scaleEffect(scale)
        .saturation(isEnabled ? 1 : 0)
        .opacity(isEnabled ? 1 : 0.45)
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
        .animation(reduceMotion ? nil : Motion.hover, value: hover)
        .animation(reduceMotion ? nil : Motion.snappy, value: isRunning)
    }

    private var scale: CGFloat {
        guard !reduceMotion, isEnabled else { return 1 }
        if configuration.isPressed { return 0.95 }
        return hover ? 1.04 : 1
    }

    // MARK: Layers

    /// Soft light around the button. It breathes while the button waits for the user (in Core Animation, so it
    /// costs no CPU) and dims while a task runs.
    private var glow: some View {
        let showsGlow = isEnabled && contrast == .standard
        return BreathingGlow(color: style.glow, breathes: showsGlow && !isRunning, restingOpacity: isRunning ? 0.3 : 0.45)
            .frame(width: size * 1.7, height: size * 1.7)
            .scaleEffect(hover && showsGlow && !reduceMotion ? 1.08 : 1)
            .opacity(showsGlow ? 1 : 0)
    }

    /// The ring of the prominent look, with light travelling round it and a dark gap between it and the disk.
    private var halo: some View {
        ZStack {
            Circle().fill(.black.opacity(0.18))
            FlowingRing(colors: [Color(hex: 0x6FD3FF), Color(rgb: ScanButtonTokens.leading), Color(rgb: ScanButtonTokens.trailing).opacity(0.55),
                                 Color(hex: 0xE08BFF), Color(rgb: ScanButtonTokens.trailing), Color(rgb: ScanButtonTokens.leading).opacity(0.55)],
                        lineWidth: 3)
        }
        .frame(width: size * 1.16, height: size * 1.16)
        .shadow(color: style.glow.opacity(contrast == .increased ? 0 : 0.7), radius: size * 0.08)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: lineWidth)
            if let progress {
                Circle()
                    .trim(from: 0, to: max(0.01, progress))
                    .stroke(arcGradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: progress)
            } else {
                SpinningArc(lineWidth: lineWidth, color: .white)
            }
        }
        .frame(width: ringDiameter, height: ringDiameter)
    }

    private var arcGradient: AngularGradient {
        AngularGradient(colors: [style.accentTop.opacity(0.75), style.glow, .white], center: .center)
    }

    private var disk: some View {
        ZStack {
            if isProminent {
                Circle().fill(LinearGradient(colors: [Color(rgb: ScanButtonTokens.leading), Color(rgb: ScanButtonTokens.trailing)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                Circle().fill(LinearGradient(colors: [style.accentTop, style.accentBottom], startPoint: .top, endPoint: .bottom))
            }
            // Soft light from above, faded out before the label so it keeps its contrast.
            Circle().fill(RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0)], center: UnitPoint(x: 0.5, y: 0.06),
                                         startRadius: 0, endRadius: size * 0.5))
            if isRunning { Circle().fill(.black.opacity(0.16)) }
            if configuration.isPressed { Circle().fill(.black.opacity(0.1)) }
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.08), .black.opacity(0.25)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: max(1, size / 70))
            if contrast == .increased { Circle().strokeBorder(.white, lineWidth: 2) }
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: size * 0.09, y: size * 0.05)
    }
}

/// A quarter arc turning about once a second; a dotted ring under Reduce Motion.
private struct SpinningArc: View {
    let lineWidth: CGFloat
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Circle().stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [0.1, lineWidth * 2]))
        } else {
            SpinnerRing(lineWidth: lineWidth, color: color)
        }
    }
}

#Preview("Hero button") {
    HStack(spacing: 60) {
        HeroActionButton(title: "Scan") {}
        HeroActionButton(title: "Scan", phase: .running(progress: 0.62), action: {}, stop: {})
        HeroActionButton(title: "Clean", phase: .running(progress: nil)) {}
    }
    .padding(60)
    .immersiveScene(.smartCare)
}
