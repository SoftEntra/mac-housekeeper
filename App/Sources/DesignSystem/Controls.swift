import SwiftUI
import AppKit

// MARK: - Controls

/// Indeterminate or determinate progress ring used while scanning and working.
struct ProgressRing: View {
    var progress: Double?
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress.map { max(0.02, min($0, 1)) } ?? 0.28)
                .stroke(AngularGradient(colors: [tint.opacity(0.55), tint], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .rotationEffect(.degrees(progress == nil && spin ? 360 : 0))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: progress)
        }
        .onAppear {
            guard progress == nil, !reduceMotion else { return }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
        }
        .accessibilityHidden(true)
    }
}

/// Thin rounded capacity bar. Callers describe the value to VoiceOver on their container.
struct CapacityBar: View {
    let fraction: Double
    var tint: Color = .accentColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.09))
                if clamped > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, geometry.size.width * clamped))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Native macOS search field.
struct SearchField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.sendsSearchStringImmediately = true
        field.target = context.coordinator
        field.action = #selector(Coordinator.changed(_:))
        field.setAccessibilityLabel(prompt)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
        // AppKit views take their look from the window, not from SwiftUI. On a scene (always dark) the field must
        // be dark even in a light window; elsewhere it follows the window as before.
        let name: NSAppearance.Name? = context.environment.sceneStyle == nil ? nil
            : (context.environment.colorSchemeContrast == .increased ? .accessibilityHighContrastDarkAqua : .darkAqua)
        if field.appearance?.name != name { field.appearance = name.flatMap(NSAppearance.init(named:)) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    @MainActor
    final class Coordinator: NSObject {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        @objc func changed(_ sender: NSSearchField) { text.wrappedValue = sender.stringValue }
    }
}
