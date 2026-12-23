import SwiftUI
import CleanerKit

/// The five Smart Care checks and the area each one belongs to.
enum CheckupLane: String, CaseIterable, Identifiable {
    case junk, security, performance, apps, clutter

    var id: String { rawValue }

    init?(checkID: String) { self.init(rawValue: checkID) }

    var area: Area {
        switch self {
        case .junk: .cleanup
        case .security: .protection
        case .performance: .performance
        case .apps: .applications
        case .clutter: .myFiles
        }
    }

    /// Where "Review" takes the user.
    var module: Module {
        switch self {
        case .junk: .junk
        case .security: .security
        case .performance: .loginItems
        case .apps: .uninstaller
        case .clutter: .largeFiles
        }
    }

    var title: String { area.title }
}

/// The Smart Care illustration: a laptop with the five areas on an orbit around it.
/// The home screen shows the areas circling it instead (see `LaptopScene`). While scanning, a light sweeps the orbit and each area shows its own progress, then a badge when its check is done.
struct CheckupArtwork: View {
    enum LaneState: Equatable {
        case waiting
        case scanning(Double)
        case done(needsAttention: Bool)
    }

    var states: [CheckupLane: LaneState] = [:]
    var isScanning = false
    var size: CGFloat = 300
    @Environment(\.sceneStyle) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var style: SceneStyle { scene ?? SceneStyle(.smartCare) }
    /// The orbit is an ellipse, so the wide laptop fits inside it.
    private var orbit: CGSize { CGSize(width: size * 0.41, height: size * 0.35) }
    private var height: CGFloat { size * 0.9 }
    private var satellite: CGFloat { max(30, size * 0.15) }

    var body: some View {
        ZStack {
            BreathingGlow(color: style.glow, restingOpacity: 0.32)
                .frame(width: size * 1.2, height: size * 1.2)
            Ellipse()
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                .frame(width: orbit.width * 2, height: orbit.height * 2)
            if isScanning && !reduceMotion {
                SpinnerRing(lineWidth: 2, color: .white.opacity(0.7), period: 3.2, length: 0.16)
                    .frame(width: orbit.width * 2, height: orbit.width * 2)
                    .scaleEffect(x: 1, y: orbit.height / orbit.width)
            }
            LaptopScene(isScanning: isScanning)
                .frame(width: size * 0.56, height: size * 0.56 * LaptopScene.laptopAspect)
                .offset(y: -size * 0.02)
            ForEach(Array(CheckupLane.allCases.enumerated()), id: \.element) { index, lane in
                let angle = Angle.degrees(-90 + Double(index) * 72)
                SatelliteView(lane: lane, state: states[lane] ?? .waiting, isScanning: isScanning, side: satellite)
                    .offset(x: cos(angle.radians) * orbit.width, y: sin(angle.radians) * orbit.height)
            }
        }
        .frame(width: size, height: height)
        .accessibilityHidden(true)
    }
}

private struct SatelliteView: View {
    let lane: CheckupLane
    let state: CheckupArtwork.LaneState
    let isScanning: Bool
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            GlyphTile(symbol: lane.area.symbol, palette: lane.area.palette, size: side)
                .shadow(color: lane.area.palette.bottom.opacity(0.65), radius: side * 0.22, y: side * 0.08)
                .opacity(waiting ? 0.55 : 1)
                .scaleEffect(waiting ? 0.92 : 1)
            if case let .scanning(progress) = state {
                ZStack {
                    Circle().stroke(.white.opacity(0.16), lineWidth: 3)
                    Circle().trim(from: 0, to: max(0.02, min(progress, 1)))
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: side * 1.42, height: side * 1.42)
                .transition(.opacity)
            }
            if case let .done(needsAttention) = state {
                Image(systemName: needsAttention ? "exclamationmark" : "checkmark")
                    .font(.system(size: side * 0.24, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: side * 0.44, height: side * 0.44)
                    .background(Circle().fill(needsAttention ? Color(hex: 0xE8590C) : Color(hex: 0x1E9E5A)))
                    .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                    .offset(x: side * 0.42, y: -side * 0.42)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.snappy, value: state)
    }

    private var waiting: Bool {
        isScanning && state == .waiting
    }
}

/// The success mark on Done screens: a glowing disc whose ring draws itself before the check appears.
struct SuccessEmblem: View {
    var size: CGFloat = 132
    var warning = false
    @Environment(\.sceneStyle) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringDrawn = false
    @State private var markShown = false

    var body: some View {
        let style = scene ?? SceneStyle(.success)
        ZStack {
            BreathingGlow(color: style.glow, breathes: false, restingOpacity: 0.5)
                .frame(width: size * 1.9, height: size * 1.9)
            Circle()
                .fill(LinearGradient(colors: [style.accentTop, style.accentBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().fill(RadialGradient(colors: [.white.opacity(0.28), .white.opacity(0)], center: UnitPoint(x: 0.5, y: 0.08),
                                                      startRadius: 0, endRadius: size * 0.5)))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: size * 0.08, y: size * 0.05)
            Circle()
                .trim(from: 0, to: ringDrawn || reduceMotion ? 1 : 0)
                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size * 1.2, height: size * 1.2)
            Image(systemName: warning ? "exclamationmark" : "checkmark")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .scaleEffect(markShown || reduceMotion ? 1 : 0.3)
                .opacity(markShown || reduceMotion ? 1 : 0)
        }
        .frame(width: size * 1.3, height: size * 1.3)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.6)) { ringDrawn = true }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.4)) { markShown = true }
        }
    }
}

#Preview("Checkup artwork") {
    HStack(spacing: 40) {
        CheckupArtwork(size: 260)
        CheckupArtwork(states: [.junk: .done(needsAttention: false), .security: .scanning(0.4), .performance: .scanning(0.1)],
                   isScanning: true, size: 260)
        SuccessEmblem()
    }
    .padding(40)
    .immersiveScene(.smartCare)
}
