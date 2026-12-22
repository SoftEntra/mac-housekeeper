import SwiftUI
import CleanerKit

/// Type scale, largest first:
/// `display` (scene headlines) → `hero` (totals and summary headlines) → `sceneTitle` (panel and section titles)
/// → `.headline` → `.body` → `.callout` → `.caption`, with `eyebrow` for the small area label above a headline
/// and `figure` for numbers inside cards. Text styles below `sceneTitle` are the system ones.
extension Font {
    /// Scene headlines on intro, summary and done screens.
    static let display = Font.system(size: 44, weight: .heavy, design: .rounded)
    /// Rounded display face for headlines and totals on hero screens.
    static let hero = Font.system(size: 30, weight: .bold, design: .rounded)
    /// Titles of panels and sections on scenes.
    static let sceneTitle = Font.system(size: 20, weight: .bold, design: .rounded)
    /// Small capitalised label naming the area above a headline. Use with `.textCase(.uppercase)` and tracking.
    static let eyebrow = Font.system(.caption, design: .rounded).weight(.bold)
    /// Figures inside cards and tiles.
    static let figure = Font.system(.title2, design: .rounded).weight(.semibold).monospacedDigit()
}

/// A number that counts up to its value when it appears or changes, as totals do on summary screens.
/// VoiceOver always reads the final value, and Reduce Motion shows it straight away.
struct CountingText: View {
    let value: Double
    let format: (Double) -> String
    var animation: Animation = Motion.count
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double?

    init(value: Double, animation: Animation = Motion.count, format: @escaping (Double) -> String) {
        self.value = value
        self.animation = animation
        self.format = format
    }

    /// Counts a size in bytes, formatted like every other size in the app.
    init(bytes: Int64) {
        self.init(value: Double(bytes)) { ByteFormat.string(Int64($0.rounded())) }
    }

    /// Counts a whole number.
    init(count: Int) {
        self.init(value: Double(count)) { Int($0.rounded()).formatted() }
    }

    var body: some View {
        CountingLabel(value: shown ?? (reduceMotion ? value : 0), format: format)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(format(value))
            .onAppear { show(value) }
            .onChange(of: value) { _, newValue in show(newValue) }
    }

    private func show(_ target: Double) {
        if reduceMotion || shown == target {
            shown = target
        } else {
            withAnimation(animation) { shown = target }
        }
    }
}

/// Renders the interpolated value on every animation frame.
private struct CountingLabel: View, Animatable {
    var value: Double
    let format: (Double) -> String

    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(format(value))
    }
}
