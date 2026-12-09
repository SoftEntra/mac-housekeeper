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
    let module: Module
    let headline: String
    let detail: String
    var bullets: [String] = []
    var buttonTitle = "Scan"
    var extra: AnyView?
    let action: () -> Void

    var body: some View {
        CenteredScroll {
            introContent
        }
    }

    private var introContent: some View {
        VStack(spacing: 18) {
            Image(systemName: module.symbol)
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(headline).font(.largeTitle.weight(.semibold)).multilineTextAlignment(.center)
            Text(detail).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 560)
            if !bullets.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(bullets, id: \.self) { Label($0, systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                }
            }
            if let extra { extra }
            Button(action: action) {
                Text(buttonTitle).frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .keyboardShortcut(.defaultAction)
        }
        .padding(40)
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
    let title: String
    let progress: Double?
    let message: String
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            if let progress, progress > 0 {
                ProgressView(value: min(max(progress, 0), 1)).frame(width: 320)
            } else {
                ProgressView().controlSize(.large)
            }
            Text(title).font(.title2.weight(.medium))
            Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 480)
            if let onCancel { Button("Stop", action: onCancel).keyboardShortcut(.cancelAction) }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Completion summary with Undo.
struct DoneView: View {
    @Environment(AppState.self) private var state
    let freed: Int64
    let count: Int
    let failures: Int
    let session: String?
    var verb = "Cleaned"
    let onAgain: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: failures == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 64)).foregroundStyle(failures == 0 ? Color.success : Color.warning)
            Text(freed > 0 ? "\(verb) \(ByteFormat.string(freed))" : "\(verb) \(count) item\(count == 1 ? "" : "s")")
                .font(.largeTitle.weight(.semibold))
            if failures > 0 {
                Text("\(failures) item\(failures == 1 ? "" : "s") could not be removed.").foregroundStyle(.secondary)
            }
            HStack {
                if let session {
                    Button("Undo") {
                        Task {
                            let result = await Journal.shared.undo(session: session)
                            state.show("Restored \(result.restored) items.")
                            onAgain()
                        }
                    }
                }
                Button("Scan Again", action: onAgain).buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bottom bar with the selection total and the primary action.
struct ActionBar<Leading: View>: View {
    let selectedBytes: Int64
    let selectedCount: Int
    let actionTitle: String
    var destructive = true
    var disabled = false
    @ViewBuilder var leading: Leading
    let action: () -> Void

    var body: some View {
        HStack {
            leading
            Spacer()
            Text(selectedBytes > 0 ? "\(ByteFormat.string(selectedBytes)) selected" : "\(selectedCount) selected")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Button(role: destructive ? .destructive : nil, action: action) {
                Text(actionTitle).frame(minWidth: 90)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(disabled || selectedCount == 0)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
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
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title.weight(.semibold))
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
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
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                if showPath || subtitle != nil {
                    Text(subtitle ?? (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            Text(ByteFormat.string(size)).monospacedDigit().foregroundStyle(.secondary)
        }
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
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .task(id: url) {
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                           scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
                if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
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
        Text(level.rawValue.capitalized)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
            .accessibilityLabel("Safety: \(level.rawValue)")
    }
    private var color: Color {
        switch level { case .safe: Color.success; case .review: Color.warning; case .expert: Color.danger }
    }
}

/// Tri-state checkbox for groups.
struct TriStateToggle: View {
    let state: Bool?   // nil = mixed
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: state == true ? "checkmark.square.fill" : (state == nil ? "minus.square.fill" : "square"))
                .foregroundStyle(state == false ? Color.secondary : Color.accentColor)
                .font(.title3)
        }
        .buttonStyle(.plain)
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
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(Color.warning)
            Text(text).font(.callout)
            Spacer()
            if let buttonTitle, let action { Button(buttonTitle, action: action) }
        }
        .padding(10)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 20)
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
