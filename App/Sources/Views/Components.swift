import SwiftUI
import QuickLookUI
import QuickLookThumbnailing
import CleanerKit

/// Standard states of a module screen: Intro → Scanning → Results → Done (docs/features/README.md §S4).
enum ScanPhase: Equatable {
    case intro
    case scanning(progress: Double, message: String)
    case results
    case working(String)
    case done(freed: Int64, count: Int, failures: Int, session: String?)

    var isBusy: Bool {
        switch self { case .scanning, .working: true; default: false }
    }
}

/// Intro screen shown before the first scan.
struct ModuleIntro: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let module: Module
    let headline: String
    let detail: String
    var bullets: [String] = []
    var buttonTitle = "Scan"
    var extra: AnyView?
    /// Content below the primary button, such as status tiles.
    var footer: AnyView?
    let action: () -> Void

    var body: some View {
        CenteredScroll {
            introContent
        }
        .background(IntroBackdrop(hue: module.hue))
    }

    private var introContent: some View {
        VStack(spacing: 18) {
            ModuleArtwork(module: module)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.92)
                .opacity(appeared || reduceMotion ? 1 : 0)
                .padding(.bottom, 2)
            VStack(spacing: 10) {
                Text(headline).font(.hero).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(detail).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .lineSpacing(3).frame(maxWidth: Metrics.readableWidth)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .offset(y: appeared || reduceMotion ? 0 : 8)
            .opacity(appeared || reduceMotion ? 1 : 0)
            if !bullets.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(bullets, id: \.self) { bullet in
                        Label {
                            Text(bullet)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.success)
                        }
                    }
                }
                .padding(.top, 2)
            }
            if let extra { extra }
            Button(action: action) {
                Text(buttonTitle).fontWeight(.semibold).frame(minWidth: 150)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .buttonBorderShape(.capsule)
            .keyboardShortcut(.defaultAction)
            .shadow(color: module.hue.opacity(0.3), radius: 12, y: 5)
            .padding(.top, 6)
            if let footer {
                footer
                    .padding(.top, 14)
                    .opacity(appeared || reduceMotion ? 1 : 0)
            }
        }
        .padding(28)
        .onAppear { withAnimation(reduceMotion ? nil : Motion.appear) { appeared = true } }
    }
}

/// Centers its content when it fits and scrolls when it does not. Content taller than the
/// window must never be laid out unclipped: it pushes the whole split view out of the window.
struct CenteredScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Progress screen during a scan or cleanup.
struct ScanningView: View {
    @Environment(AppState.self) private var state
    let title: String
    let progress: Double?
    let message: String
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Circle().fill(tint.opacity(0.07)).frame(width: 196, height: 196)
                Circle().fill(Color(nsColor: .controlBackgroundColor).opacity(0.6)).frame(width: 128, height: 128)
                ProgressRing(progress: progress.flatMap { $0 > 0 ? $0 : nil }, tint: tint, lineWidth: 9)
                    .frame(width: 152, height: 152)
                if let progress, progress > 0 {
                    Text(min(progress, 1), format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                } else if let module = state.selection {
                    ModuleIcon(module: module, size: 54)
                }
            }
            .frame(width: 196, height: 196)
            .padding(.bottom, 6)
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityValue(progress.map { "\(Int(min($0, 1) * 100)) percent" } ?? "In progress")
            Text(title).font(.title2.weight(.semibold))
            Text(message.isEmpty ? " " : message).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
                .multilineTextAlignment(.center).frame(maxWidth: 480, minHeight: 34, alignment: .top).help(message)
                .accessibilityHidden(message.isEmpty)
            if let onCancel {
                Button("Stop", action: onCancel).keyboardShortcut(.cancelAction)
                    .buttonBorderShape(.capsule).controlSize(.large)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(IntroBackdrop(hue: tint))
    }

    private var tint: Color { state.selection?.hue ?? .accentColor }
}

/// Completion summary with Undo.
struct DoneView: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let freed: Int64
    let count: Int
    let failures: Int
    let session: String?
    var verb = "Cleaned"
    let onAgain: () -> Void

    private var statusColor: Color { failures == 0 ? .success : .warning }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Circle().fill(statusColor.opacity(0.1)).frame(width: 150, height: 150)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.5)
                Circle().strokeBorder(statusColor.opacity(0.18)).frame(width: 122, height: 122)
                Image(systemName: failures == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 70)).foregroundStyle(.white, statusColor)
                    .shadow(color: statusColor.opacity(0.35), radius: 10, y: 5)
                    .symbolEffect(.bounce, value: appeared)
            }
            .scaleEffect(appeared || reduceMotion ? 1 : 0.7)
            .opacity(appeared || reduceMotion ? 1 : 0)
            .accessibilityHidden(true)
            .padding(.bottom, 4)
            Text(freed > 0 ? "\(verb) \(ByteFormat.string(freed))" : "\(verb) \(Plural.count(count, "item"))")
                .font(.hero)
                .accessibilityAddTraits(.isHeader)
            Group {
                if failures > 0 {
                    Text("\(Plural.count(failures, "item")) could not be removed.")
                } else if freed > 0 && count > 0 {
                    Text(Plural.count(count, "item"))
                } else {
                    Text("All done.")
                }
            }
            .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                if let session {
                    Button {
                        Task {
                            let result = await Journal.shared.undo(session: session)
                            state.show("Restored \(Plural.count(result.restored, "item")).")
                            onAgain()
                        }
                    } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                }
                Button("Scan Again", action: onAgain).buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .padding(.top, 6)
            if count > 0 {
                Button("View History") { state.selection = .history }
                    .buttonStyle(.link).font(.callout)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.7)) { appeared = true } }
        .background(IntroBackdrop(hue: failures == 0 ? .green : .orange))
    }
}

/// Bottom bar with the selection total and the primary action.
struct ActionBar<Leading: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selectedBytes: Int64
    let selectedCount: Int
    let actionTitle: String
    var destructive = true
    var disabled = false
    @ViewBuilder var leading: Leading
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            leading
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(selectedBytes > 0 ? ByteFormat.string(selectedBytes) : "\(selectedCount) selected")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(selectedCount == 0 ? .secondary : .primary)
                if selectedBytes > 0 {
                    Text("\(Plural.count(selectedCount, "item")) selected")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selectedCount)
            .accessibilityElement(children: .combine)
            Button(role: destructive ? .destructive : nil, action: action) {
                Text(actionTitle).fontWeight(.semibold).frame(minWidth: 96)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(disabled || selectedCount == 0)
        }
        .padding(.horizontal, Metrics.gutter).padding(.vertical, 11)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

extension ActionBar where Leading == EmptyView {
    init(selectedBytes: Int64, selectedCount: Int, actionTitle: String, destructive: Bool = true, disabled: Bool = false,
         action: @escaping () -> Void) {
        self.init(selectedBytes: selectedBytes, selectedCount: selectedCount, actionTitle: actionTitle,
                  destructive: destructive, disabled: disabled, leading: { EmptyView() }, action: action)
    }
}

/// Header with title, subtitle and trailing controls.
struct ModuleHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @Environment(AppState.self) private var state
    @ViewBuilder var trailing: Trailing

    private var heading: some View {
        HStack(spacing: 13) {
            if let module = state.selection {
                ModuleIcon(module: module, size: 40)
                    .shadow(color: module.hue.opacity(0.25), radius: 5, y: 2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    .lineLimit(2)
                Text(subtitle).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                heading.frame(minWidth: 300)
                HStack(spacing: 8) { trailing }.fixedSize()
            }
            VStack(alignment: .leading, spacing: 12) {
                heading
                HStack(spacing: 8) { trailing }
            }
        }
        .padding(.horizontal, Metrics.gutter).padding(.top, 18).padding(.bottom, 14)
        .background(HeaderBackdrop(hue: state.selection?.hue ?? .accentColor))
    }
}

extension ModuleHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) { self.init(title: title, subtitle: subtitle, trailing: { EmptyView() }) }
}

/// A row showing one file with an icon, path, size and context actions.
struct FileRow: View {
    let url: URL
    let size: Int64
    var subtitle: String?
    var showPath = true
    var thumbnail = false

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if thumbnail {
                    ThumbnailView(url: url, side: 36)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                if showPath || subtitle != nil {
                    Text(subtitle ?? (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            Text(ByteFormat.string(size)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .help(url.path)
        .contextMenu { FileActions(url: url) }
        .accessibilityElement(children: .combine)
    }
}

/// Quick Look thumbnail with the file icon as placeholder.
struct ThumbnailView: View {
    let url: URL
    let side: CGFloat
    @State private var image: NSImage?

    var body: some View {
        Image(nsImage: image ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable().scaledToFit()
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .animation(.easeOut(duration: 0.2), value: image)
            .task(id: url) {
                image = nil
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                           scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
                if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                    guard !Task.isCancelled else { return }
                    image = rep.nsImage
                }
            }
    }
}

/// Reveal / Quick Look / copy path actions.
struct FileActions: View {
    let url: URL
    var body: some View {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        Button("Quick Look") { QuickLook.show(url) }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
        }
    }
}

/// Minimal Quick Look panel controller.
@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var urls: [URL] = []

    static func show(_ url: URL) {
        shared.urls = [url]
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = shared
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { urls[index] as NSURL }
    }
}

/// Safety-level badge.
struct SafetyBadge: View {
    let level: SafetyLevel
    var body: some View {
        Tag(text: level.rawValue.capitalized, tint: color)
            .accessibilityLabel("Safety: \(level.rawValue)")
    }
    private var color: Color {
        switch level { case .safe: Color.success; case .review: Color.warning; case .expert: Color.danger }
    }
}

/// Tri-state checkbox for groups, drawn like the system checkbox with a larger hit area.
struct TriStateToggle: View {
    let state: Bool?   // nil = mixed
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            let on = state != false
            let shape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
            ZStack {
                shape.fill(on ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(Color(nsColor: .controlBackgroundColor)))
                shape.strokeBorder(on ? Color.black.opacity(0.08) : Color.primary.opacity(hover && isEnabled ? 0.5 : 0.3), lineWidth: on ? 0.5 : 1)
                if on {
                    Image(systemName: state == nil ? "minus" : "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .frame(width: 16, height: 16)
            .shadow(color: .black.opacity(on ? 0.12 : 0.04), radius: 0.5, y: 0.5)
            .opacity(isEnabled ? 1 : 0.4)
            .padding(4)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : Motion.snappy, value: state)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("Include")
        .accessibilityValue(state == true ? "Selected" : (state == nil ? "Partially selected" : "Not selected"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// Confirmation shown before destructive actions.
struct ConfirmRemoval: ViewModifier {
    @Binding var isPresented: Bool
    let count: Int
    let bytes: Int64
    let permanently: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            permanently ? "Permanently delete \(Plural.count(count, "item"))?" : "Move \(Plural.count(count, "item")) to the Trash?",
            isPresented: $isPresented, titleVisibility: .visible
        ) {
            Button(permanently ? "Delete \(ByteFormat.string(bytes))" : "Move to Trash", role: .destructive, action: action)
        } message: {
            Text(permanently ? "This cannot be undone." : "You can undo this from the Edit menu or the History view.")
        }
    }
}

extension View {
    func confirmRemoval(isPresented: Binding<Bool>, count: Int, bytes: Int64, permanently: Bool = false,
                        action: @escaping () -> Void) -> some View {
        modifier(ConfirmRemoval(isPresented: isPresented, count: count, bytes: bytes, permanently: permanently, action: action))
    }
}

/// Banner explaining a missing permission or helper.
struct NoticeBanner: View {
    let symbol: String
    let text: String
    var buttonTitle: String?
    var tint: Color = .warning
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint).font(.body.weight(.semibold))
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            Text(text).font(.callout).layoutPriority(1)
            Spacer()
            if let buttonTitle, let action { Button(buttonTitle, action: action).fixedSize().controlSize(.regular) }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous).strokeBorder(tint.opacity(0.22)))
        .padding(.horizontal, Metrics.gutter).padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }
}

extension Date {
    var relative: String { formatted(.relative(presentation: .named)) }
}

/// Status colours that keep at least 4.5:1 contrast for small text in light and dark mode
/// (system orange/green measure under 2:1 on light backgrounds).
extension Color {
    static let warning = Color.adaptive(light: 0xA64B00, dark: 0xFF9F0A)
    static let success = Color.adaptive(light: 0x146C2E, dark: 0x32D74B)
    static let danger = Color.adaptive(light: 0xC0201A, dark: 0xFF6961)

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
                .map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
