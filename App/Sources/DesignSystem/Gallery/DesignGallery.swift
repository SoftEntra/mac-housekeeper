#if DEBUG
import SwiftUI
import AppKit
import CleanerKit
import DesignTokens

/// Debug-only window that shows every design-system component on every scene, with switches for the
/// accessibility variants and the macOS 14 fallbacks (Phase 1, task P1.10).
/// Open it from Debug › Design Gallery, or launch the app with `-OpenDesignGallery YES`. For scripted screenshots,
/// launch arguments set the starting state: `-DesignGalleryScene cleanup`, `-DesignGalleryReduceMotion YES`,
/// `-DesignGalleryReduceTransparency YES`, `-DesignGalleryIncreaseContrast YES`, `-DesignGalleryLegacy YES` and
/// `-DesignGalleryLightWindow YES` and `-DesignGalleryDrift NO`.
@MainActor
enum DesignGallery {
    private static var window: NSWindow?

    static func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let controller = NSHostingController(rootView: DesignGalleryView().environment(AppState.shared))
        controller.sizingOptions = []
        let window = NSWindow(contentViewController: controller)
        window.title = "Design Gallery"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 1180, height: 880))
        window.center()
        self.window = window
        setLightWindow(UserDefaults.standard.bool(forKey: "DesignGalleryLightWindow"))
        window.makeKeyAndOrderFront(nil)
    }

    /// Forces the light appearance on the gallery window, to check scenes in a Mac set to Light Mode.
    static func setLightWindow(_ light: Bool) {
        window?.appearance = light ? NSAppearance(named: .aqua) : nil
    }
}

/// Menu command that opens the gallery.
struct DesignGalleryCommands: Commands {
    var body: some Commands {
        CommandMenu("Debug") {
            Button("Design Gallery") { DesignGallery.show() }
                .keyboardShortcut("g", modifiers: [.command, .option, .control])
        }
    }
}

struct DesignGalleryView: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast
    @State private var scene = SceneKey(rawValue: UserDefaults.standard.string(forKey: "DesignGalleryScene") ?? "") ?? .smartCare
    @State private var reduceMotion = UserDefaults.standard.bool(forKey: "DesignGalleryReduceMotion")
    @State private var reduceTransparency = UserDefaults.standard.bool(forKey: "DesignGalleryReduceTransparency")
    @State private var increaseContrast = UserDefaults.standard.bool(forKey: "DesignGalleryIncreaseContrast")
    @State private var legacy = UserDefaults.standard.bool(forKey: "DesignGalleryLegacy")
    @State private var lightWindow = UserDefaults.standard.bool(forKey: "DesignGalleryLightWindow")
    @State private var drifts = UserDefaults.standard.object(forKey: "DesignGalleryDrift") as? Bool ?? true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                header
                GallerySection(title: "Scenes", note: "Click a scene to show the gallery on it. Ratios are secondary text on the lightest colour.") {
                    ScenesGrid(selection: $scene)
                }
                GallerySection(title: "Type and text roles") { TypeSamples(scene: scene) }
                GallerySection(title: "Primary button") { HeroSamples() }
                GallerySection(title: "Buttons") { ButtonSamples() }
                GallerySection(title: "Controls") { ControlSamples() }
                GallerySection(title: "Glass surfaces") { SurfaceSamples() }
                GallerySection(title: "Areas and tools") { AreaSamples() }
                GallerySection(title: "Sounds") { SoundSamples() }
            }
            .padding(.horizontal, 36).padding(.top, 44).padding(.bottom, 48)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .immersiveScene(scene, drifts: drifts)
        .environment(\._accessibilityReduceMotion, reduceMotion || systemReduceMotion)
        .environment(\._accessibilityReduceTransparency, reduceTransparency || systemReduceTransparency)
        .environment(\._colorSchemeContrast, increaseContrast ? .increased : systemContrast)
        .environment(\.legacyRendering, legacy)
        .frame(minWidth: 920, minHeight: 640)
        .onChange(of: lightWindow) { _, light in DesignGallery.setLightWindow(light) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Phase 1 · Design system").font(.eyebrow).textCase(.uppercase).tracking(1.2)
                .foregroundStyle(.sceneSecondary)
            Text("Design Gallery").font(.display)
            Text("Every component on the \(scene.title) scene. Use the switches to check the accessibility variants and the macOS 14 fallbacks.")
                .font(.title3).foregroundStyle(.sceneSecondary)
                .frame(maxWidth: 640, alignment: .leading)
            HStack(alignment: .center, spacing: 18) {
                Picker("Scene", selection: $scene) {
                    ForEach(SceneKey.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .frame(width: 210)
                Divider().frame(height: 22)
                Toggle("Reduce Motion", isOn: $reduceMotion)
                Toggle("Reduce Transparency", isOn: $reduceTransparency)
                Toggle("Increase Contrast", isOn: $increaseContrast)
                Divider().frame(height: 22)
                Toggle("macOS 14 rendering", isOn: $legacy)
                Toggle("Light window", isOn: $lightWindow)
                Toggle("Drift", isOn: $drifts)
            }
            .toggleStyle(.checkbox)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .glassPanel()
        }
    }
}

// MARK: - Sections

private struct GallerySection<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.sceneTitle).accessibilityAddTraits(.isHeader)
                if let note { Text(note).font(.callout).foregroundStyle(.sceneSecondary) }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ScenesGrid: View {
    @Binding var selection: SceneKey

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
            ForEach(SceneKey.allCases, id: \.self) { key in
                let palette = ScenePalette.palette(for: key)
                let lightest = palette.lightest
                let ratio = RGB.contrast(RGB.white.composited(over: lightest, opacity: TextRole.secondary.opacity(increasedContrast: false)), lightest)
                Button { selection = key } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Spacer()
                        Text(key.title).font(.headline)
                        Text("Secondary \(ratio, format: .number.precision(.fractionLength(1))):1")
                            .font(.caption).foregroundStyle(.sceneSecondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
                    .background(SceneBackground(style: SceneStyle(key), drifts: false))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(selection == key ? 0.9 : 0.15), lineWidth: selection == key ? 2 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == key ? .isSelected : [])
            }
        }
    }
}

private struct TypeSamples: View {
    let scene: SceneKey
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var bytes: Int64 = 12_400_000_000
    @State private var items = 1_204

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Cleanup").font(.eyebrow).textCase(.uppercase).tracking(1.2).foregroundStyle(.sceneSecondary)
                Text("Display · 44 heavy").font(.display)
                Text("Hero · 30 bold").font(.hero)
                Text("Scene title · 20 bold").font(.sceneTitle)
                Text("Headline").font(.headline)
                Text("Body text explains what a tool does and what it will change.")
                Text("Callout for notes beside controls.").font(.callout).foregroundStyle(.sceneSecondary)
                Text("Caption for paths and small details").font(.caption).foregroundStyle(.sceneSecondary)
                Text("Figure 4.2 GB").font(.figure)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel()

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Text roles").font(.headline)
                    ForEach(TextRole.allCases, id: \.self) { role in roleRow(role) }
                }
                Divider().overlay(.white.opacity(0.15))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Counting numbers").font(.headline)
                    CountingText(bytes: bytes).font(.display)
                    HStack(spacing: 4) {
                        CountingText(count: items)
                        Text("items")
                    }
                    .foregroundStyle(.sceneSecondary)
                    Button("Count Again") {
                        bytes = Int64.random(in: 800_000_000...48_000_000_000)
                        items = Int.random(in: 40...9_000)
                    }
                    .buttonStyle(.glassPill)
                    .padding(.top, 4)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel()
        }
    }

    private func roleRow(_ role: TextRole) -> some View {
        let lightest = ScenePalette.palette(for: scene).lightest
        let opacity = role.opacity(increasedContrast: contrast == .increased)
        let ratio = RGB.contrast(RGB.white.composited(over: lightest, opacity: opacity), lightest)
        let passes = ratio >= role.minimumContrast
        return HStack {
            Text("\(role)".capitalized).foregroundStyle(SceneText(role: role))
            Spacer()
            Text("\(ratio, format: .number.precision(.fractionLength(1))):1 · needs \(role.minimumContrast, format: .number):1")
                .font(.callout.monospacedDigit()).foregroundStyle(.sceneSecondary)
            Image(systemName: passes ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundStyle(passes ? Color.green : Color.red)
                .accessibilityLabel(passes ? "Passes" : "Fails")
        }
    }
}

private struct HeroSamples: View {
    @State private var demo: HeroActionButton.Phase = .ready
    @State private var demoTask: Task<Void, Never>?
    @State private var scanned = false

    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            sample("Ready") { HeroActionButton(title: "Scan", isDefaultAction: false) {} }
            sample("Running, 42%") { HeroActionButton(title: "Scan", phase: .running(progress: 0.42), isDefaultAction: false, action: {}, stop: {}) }
            sample("Running, unknown") { HeroActionButton(title: "Scan", phase: .running(progress: nil), isDefaultAction: false, action: {}, stop: {}) }
            sample("Disabled") { HeroActionButton(title: "Clean", isDefaultAction: false) {}.disabled(true) }
            sample("Try it: Return, then Esc") {
                HeroActionButton(title: scanned ? "Clean" : "Scan", phase: demo, action: run, stop: stop)
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }

    private func sample(_ caption: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 6) {
            content()
            Text(caption).font(.caption).foregroundStyle(.sceneSecondary)
        }
    }

    private func run() {
        if scanned {
            scanned = false
            SoundPlayer.shared.play(.cleanupFinished)
            return
        }
        SoundPlayer.shared.play(.scanStarted)
        demoTask = Task {
            for step in 0...60 {
                try? await Task.sleep(for: .milliseconds(60))
                if Task.isCancelled { return }
                demo = .running(progress: Double(step) / 60)
            }
            demo = .ready
            scanned = true
            SoundPlayer.shared.play(.scanFinished)
        }
    }

    private func stop() {
        demoTask?.cancel()
        demo = .ready
    }
}

private struct ButtonSamples: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach([ControlSize.small, .regular, .large], id: \.self) { size in
                HStack(spacing: 14) {
                    Button("Clean 4.2 GB") {}.buttonStyle(.glassPillProminent)
                    Button("Rescan") {}.buttonStyle(.glassPill)
                    Button {} label: { Label("Undo", systemImage: "arrow.uturn.backward") }.buttonStyle(.glassPill)
                    Button("Review Details") {}.buttonStyle(.reviewLink)
                    Button("Disabled") {}.buttonStyle(.glassPillProminent).disabled(true)
                    Button("Disabled") {}.buttonStyle(.glassPill).disabled(true)
                    Spacer()
                    Text("\(String(describing: size))").font(.caption).foregroundStyle(.sceneTertiary)
                }
                .controlSize(size)
            }
        }
        .padding(20)
        .glassPanel()
    }
}

private struct ControlSamples: View {
    @State private var tool: Module = .uninstaller
    @State private var checks: [Bool?] = [true, nil, false]
    @State private var include = true
    @State private var query = ""
    @State private var sort = "Size"
    @State private var level = 0.6

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                GlassTabStrip(selection: $tool, items: Area.applications.tools.map { .init(value: $0, title: $0.title) })
                GlassTabStrip(selection: $tool, items: Area.applications.tools.map { .init(value: $0, title: $0.title, symbol: $0.tileSymbol) })
                Text("Selected: \(tool.title)").font(.callout).foregroundStyle(.sceneSecondary)
            }
            HStack(spacing: 22) {
                ForEach(checks.indices, id: \.self) { index in
                    HStack(spacing: 4) {
                        GlassCheckbox(state: checks[index]) { checks[index] = checks[index] == true ? false : true }
                        Text(checks[index] == nil ? "Mixed" : (checks[index] == true ? "On" : "Off"))
                    }
                }
                HStack(spacing: 4) {
                    GlassCheckbox(state: true) {}.disabled(true)
                    Text("Disabled").foregroundStyle(.sceneSecondary)
                }
                Toggle("Include in Run", isOn: $include).toggleStyle(.switch)
            }
            HStack(spacing: 18) {
                SearchField(prompt: "Search files", text: $query).frame(width: 240)
                Picker("Sort by", selection: $sort) {
                    ForEach(["Size", "Name", "Date"], id: \.self) { Text($0) }
                }
                .frame(width: 180)
                Slider(value: $level).frame(width: 160)
                ProgressRing(progress: level, tint: .white, lineWidth: 5).frame(width: 34, height: 34)
                CapacityBar(fraction: level, tint: .white, height: 6).frame(width: 140)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }
}

private struct SurfaceSamples: View {
    @Environment(\.sceneStyle) private var scene

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            card(title: "Glass panel", figure: "128 GB free", detail: "The standard container on scenes")
                .glassPanel()
            card(title: "Hover card", figure: "3 login items", detail: "Brightens on hover")
                .glassHoverCard()
            Button {} label: {
                card(title: "Card button", figure: "Review", detail: "The whole card is clickable")
            }
            .buttonStyle(.glassCard)
            card(title: "Tinted glass", figure: "No threats", detail: "Takes the scene's accent")
                .glassPanel(tint: scene?.tint)
        }
    }

    private func card(title: String, figure: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.sceneSecondary)
            Text(figure).font(.figure)
            Text(detail).font(.caption).foregroundStyle(.sceneSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
    }
}

private struct AreaSamples: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
            ForEach(Area.allCases) { area in
                HStack(spacing: 12) {
                    GlyphTile(symbol: area.symbol, palette: area.palette, size: 40)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(area.title).font(.headline)
                        HStack(spacing: 6) {
                            ForEach(area.tools) { ModuleIcon(module: $0, size: 22).help($0.title) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .glassPanel()
            }
        }
    }
}

private struct SoundSamples: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 12) {
            ForEach(SoundPlayer.Cue.allCases) { cue in
                Button { SoundPlayer.shared.preview(cue) } label: { Label(cue.title, systemImage: "speaker.wave.2.fill") }
                    .buttonStyle(.glassPill)
            }
            Spacer()
            Text("App setting \(state.settings.playSounds ? "on" : "off") · System interface sounds \(SoundPlayer.systemAllowsInterfaceSounds ? "on" : "off")")
                .font(.callout).foregroundStyle(.sceneSecondary)
        }
        .padding(20)
        .glassPanel()
    }
}

/// Applies the gallery's accessibility launch arguments (`-DesignGalleryReduceMotion YES` and the rest) to any window,
/// so app screens can be checked in each mode. Does nothing unless one of them is set.
private struct DebugAccessibilityOverrides: ViewModifier {
    static let reduceMotion = UserDefaults.standard.bool(forKey: "DesignGalleryReduceMotion")
    static let reduceTransparency = UserDefaults.standard.bool(forKey: "DesignGalleryReduceTransparency")
    static let increaseContrast = UserDefaults.standard.bool(forKey: "DesignGalleryIncreaseContrast")
    static let legacy = UserDefaults.standard.bool(forKey: "DesignGalleryLegacy")
    static var isActive: Bool { reduceMotion || reduceTransparency || increaseContrast || legacy }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast

    func body(content: Content) -> some View {
        content
            .environment(\._accessibilityReduceMotion, Self.reduceMotion || systemReduceMotion)
            .environment(\._accessibilityReduceTransparency, Self.reduceTransparency || systemReduceTransparency)
            .environment(\._colorSchemeContrast, Self.increaseContrast ? .increased : systemContrast)
            .environment(\.legacyRendering, Self.legacy)
    }
}

extension View {
    /// Debug builds only: see `DebugAccessibilityOverrides`.
    @ViewBuilder
    func debugAccessibilityOverrides() -> some View {
        if DebugAccessibilityOverrides.isActive {
            modifier(DebugAccessibilityOverrides())
        } else {
            self
        }
    }
}
#endif
