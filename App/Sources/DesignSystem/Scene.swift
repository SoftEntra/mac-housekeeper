import SwiftUI
import DesignTokens

extension Color {
    init(rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

extension Color {
    /// Status colours on scenes (docs/design/art-direction.md). Always shown with a symbol or words, never alone.
    static let sceneGood = Color(hex: 0x7CF5C0)
    static let sceneNotice = Color(hex: 0xFFC982)
}

extension SceneKey {
    var title: String {
        switch self {
        case .smartCare: "Checkup"
        case .cleanup: "Cleanup"
        case .protection: "Protection"
        case .performance: "Performance"
        case .applications: "Applications"
        case .myFiles: "My Files"
        case .spaceLens: "Storage Map"
        case .history: "History"
        case .success: "Success"
        }
    }
}

/// SwiftUI colours of one immersive scene. The values live in `DesignTokens`, where their contrast is tested.
struct SceneStyle: Equatable, Sendable {
    let key: SceneKey
    let palette: ScenePalette

    init(_ key: SceneKey) {
        self.key = key
        palette = .palette(for: key)
    }

    var meshColors: [Color] { palette.mesh.map(Color.init(rgb:)) }
    var accentTop: Color { Color(rgb: palette.accentTop) }
    var accentBottom: Color { Color(rgb: palette.accentBottom) }
    var glow: Color { Color(rgb: palette.glow) }
    var solidPanel: Color { Color(rgb: palette.solidPanel) }
    var flat: Color { Color(rgb: palette.flat) }
    /// Tint for switches, sliders and selection on the scene.
    var tint: Color { accentTop }
}

private struct SceneStyleKey: EnvironmentKey {
    static let defaultValue: SceneStyle? = nil
}

private struct LegacyRenderingKey: EnvironmentKey {
    static let defaultValue = false
}

private struct WindowDrawsSceneKey: EnvironmentKey {
    static let defaultValue = false
}

/// The scene an immersive screen asks the window to draw behind it (and behind the sidebar).
struct RequestedScenePreference: PreferenceKey {
    static let defaultValue: SceneKey? = nil
    static func reduce(value: inout SceneKey?, nextValue: () -> SceneKey?) { value = nextValue() ?? value }
}

extension EnvironmentValues {
    /// The scene a view sits on, set by `immersiveScene(_:)`. Nil outside immersive screens.
    var sceneStyle: SceneStyle? {
        get { self[SceneStyleKey.self] }
        set { self[SceneStyleKey.self] = newValue }
    }

    /// Draws the macOS 14 fallbacks (radial scene, material glass) on newer systems too, so the Design
    /// Gallery can check them on any Mac.
    var legacyRendering: Bool {
        get { self[LegacyRenderingKey.self] }
        set { self[LegacyRenderingKey.self] = newValue }
    }

    /// True inside the main window, which draws one scene behind the sidebar and the screen together, so that
    /// `immersiveScene(_:)` asks for its scene instead of drawing a second background with a seam.
    var windowDrawsScene: Bool {
        get { self[WindowDrawsSceneKey.self] }
        set { self[WindowDrawsSceneKey.self] = newValue }
    }
}

/// White text on a scene at one level of emphasis. Increase Contrast raises the opacity of the lower levels.
struct SceneText: ShapeStyle {
    let role: TextRole

    func resolve(in environment: EnvironmentValues) -> Color {
        Color.white.opacity(role.opacity(increasedContrast: environment.colorSchemeContrast == .increased))
    }
}

extension ShapeStyle where Self == SceneText {
    /// Headlines, figures and labels on a scene.
    static var scenePrimary: SceneText { SceneText(role: .primary) }
    /// Descriptions and supporting text on a scene (at least 4.5:1).
    static var sceneSecondary: SceneText { SceneText(role: .secondary) }
    /// Hints and decoration on a scene (at least 3:1).
    static var sceneTertiary: SceneText { SceneText(role: .tertiary) }
}

/// Puts content on a full-window scene: the background, white text, the scene's tint and dark-styled
/// system controls.
private struct ImmersiveScene: ViewModifier {
    let style: SceneStyle
    let drifts: Bool
    @Environment(\.windowDrawsScene) private var windowDrawsScene

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.scenePrimary)
            .tint(style.tint)
            .background { if !windowDrawsScene { SceneBackground(style: style, drifts: drifts) } }
            .preference(key: RequestedScenePreference.self, value: style.key)
            .environment(\.sceneStyle, style)
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Shows the view on the given scene. `drifts` turns the slow background motion on (it always stops
    /// under Reduce Motion and while the window is inactive or hidden).
    func immersiveScene(_ key: SceneKey, drifts: Bool = true) -> some View {
        modifier(ImmersiveScene(style: SceneStyle(key), drifts: drifts))
    }
}
