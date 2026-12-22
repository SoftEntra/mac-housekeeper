import SwiftUI
import CleanerKit

@MainActor
@Observable
final class SmartCareModel {
    var phase: ScanPhase = .intro
    var results: [CheckResult] = []
    var progress: [String: (Double, String)] = [:]
    private var task: Task<Void, Never>?

    let checks = SmartCareCoordinator.defaultChecks

    var reclaimable: Int64 { results.reduce(0) { $0 + $1.reclaimableBytes } }
    var recommendations: [Recommendation] { results.flatMap(\.recommendations).sorted { $0.severity > $1.severity } }

    func scan() {
        progress = [:]
        phase = .scanning(progress: 0, message: "")
        task = Task {
            let results = await SmartCareCoordinator().scan { id, fraction, message in
                Task { @MainActor in
                    guard case .scanning = self.phase else { return }
                    self.progress[id] = (fraction, message)
                    let total = self.progress.values.reduce(0) { $0 + $1.0 } / Double(max(self.checks.count, 1))
                    self.phase = .scanning(progress: total, message: message)
                }
            }
            guard !Task.isCancelled else { return }
            self.results = results
            phase = .results
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    func run(state: AppState) {
        let results = self.results
        phase = .working("Cleaning safe junk…")
        Task {
            let report = await SmartCareCoordinator().applySafeActions(results)
            state.refreshEnvironment()
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: report.session)
        }
    }
}

/// The home screen. Every phase sits on the Smart Care scene (the success scene once a cleanup is done), with the
/// checkup orb as its illustration and the circular primary button at the bottom.
struct SmartCareView: View {
    @Environment(AppState.self) private var state
    @State private var model = SmartCareModel()

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case .scanning: scanning
            case .results: results
            case let .working(message): working(message)
            case let .done(freed, count, failures, session): done(freed: freed, count: count, failures: failures, session: session)
            }
        }
        .phaseTransition(model.phase)
        .immersiveScene(isDone ? .success : .smartCare)
        .navigationTitle("Checkup")
        .onChange(of: model.phase.kind) { _, _ in
            playCue()
            updateSidebar()
        }
        #if DEBUG
        .task { await SmartCarePreview.drive(model) }
        #endif
    }

    private var isDone: Bool {
        if case .done = model.phase { true } else { false }
    }

    // MARK: Intro

    private var intro: some View {
        SmartCareStage(orb: CheckupOrb()) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow("Checkup")
                    Text("Give your Mac a checkup").font(.display).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("One scan looks for junk, security risks, startup slowdowns, app problems and clutter.")
                        .font(.title3).foregroundStyle(.sceneSecondary).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 14) {
                    FeatureRow(area: .cleanup, title: "Clear safe junk", detail: "Caches, logs and leftovers that macOS rebuilds on its own")
                    FeatureRow(area: .protection, title: "Spot security risks", detail: "Adware, unsigned background items and risky settings")
                    FeatureRow(area: .performance, title: "Speed up startup", detail: "Login items and background apps you may not need")
                }
                if !state.hasFullDiskAccess { AccessNotice() }
            }
        } actions: {
            ActionDock {
                StorageGlance()
            } center: {
                HeroActionButton(title: "Scan") { model.scan() }
                Label("Nothing is removed until you choose", systemImage: "lock.shield")
                    .font(.callout).foregroundStyle(.sceneSecondary)
            } trailing: {
                LastCheckupGlance()
            }
        }
    }

    // MARK: Scanning

    private var scanning: some View {
        SmartCareStage(orb: CheckupOrb(states: laneStates, isScanning: true)) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow("Checkup")
                    Text("Checking your Mac…").font(.display).accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 2) {
                    ForEach(CheckupLane.allCases) { lane in LaneRow(lane: lane, progress: model.progress[lane.rawValue]?.0 ?? 0) }
                }
                .padding(.vertical, 8)
                .glassPanel()
                Text(currentMessage)
                    .font(.callout.monospaced()).foregroundStyle(.sceneTertiary)
                    .lineLimit(1).truncationMode(.middle)
                    .accessibilityHidden(true)
            }
        } actions: {
            ActionDock(center: {
                HeroActionButton(title: "Scan", phase: .running(progress: overallProgress), action: {}, stop: { model.cancel() })
                Text("Scans never change anything").font(.callout).foregroundStyle(.sceneSecondary)
            })
        }
    }

    // MARK: Results

    private var results: some View {
        DockedScroll {
            VStack(spacing: 30) {
                ResultsHeader(reclaimable: model.reclaimable, states: doneStates)
                ResultCards(results: model.results) { state.selection = $0 }
                if !model.recommendations.isEmpty {
                    RecommendationsPanel(title: "Recommendations", recommendations: model.recommendations) { state.selection = $0 }
                }
            }
            .frame(maxWidth: 1040)
            .padding(.horizontal, 32).padding(.vertical, 28)
        } dock: {
            ActionDock {
                if model.reclaimable > 0 {
                    Button("Scan Again") { model.scan() }.buttonStyle(.glassPill).controlSize(.large)
                }
            } center: {
                if model.reclaimable > 0 {
                    HeroActionButton(title: "Clean") { model.run(state: state) }
                    Text("Moves \(ByteFormat.string(model.reclaimable)) of safe junk to the Trash")
                        .font(.callout).foregroundStyle(.sceneSecondary)
                } else {
                    HeroActionButton(title: "Rescan") { model.scan() }
                    Text("Nothing needs cleaning right now").font(.callout).foregroundStyle(.sceneSecondary)
                }
            } trailing: {
                Button("Review Junk") { state.selection = .junk }.buttonStyle(.reviewLink)
            }
        }
    }

    // MARK: Working and done

    private func working(_ message: String) -> some View {
        SmartCareStage(orb: CheckupOrb(states: doneStates, isScanning: true)) {
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow("Checkup")
                Text(message).font(.display).accessibilityAddTraits(.isHeader)
                Text("Files go to the Trash, so you can undo this.").font(.title3).foregroundStyle(.sceneSecondary)
            }
        } actions: {
            ActionDock(center: {
                HeroActionButton(title: "Clean", phase: .running(progress: nil)) {}
                Text("Please wait").font(.callout).foregroundStyle(.sceneSecondary)
            })
        }
    }

    private func done(freed: Int64, count: Int, failures: Int, session: String?) -> some View {
        DockedScroll {
            VStack(spacing: 18) {
                SuccessEmblem(warning: failures > 0)
                Eyebrow("Checkup")
                Group {
                    if freed > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            CountingText(bytes: freed).font(.display)
                            Text("cleaned").font(.hero).foregroundStyle(.sceneSecondary)
                        }
                    } else {
                        Text(count > 0 ? "Cleaned \(Plural.count(count, "item"))" : "All done").font(.display)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Text(failures > 0 ? "\(Plural.count(failures, "item")) could not be removed. The rest went to the Trash."
                                  : "Everything went to the Trash, so you can undo this.")
                    .font(.title3).foregroundStyle(.sceneSecondary).multilineTextAlignment(.center)
                HStack(spacing: 14) {
                    if let session {
                        Button {
                            Task {
                                let result = await Journal.shared.undo(session: session)
                                state.show(result.failed.isEmpty ? "Restored \(Plural.count(result.restored, "item"))."
                                           : "Restored \(Plural.count(result.restored, "item")); \(result.failed.count) could not be restored.",
                                           isError: !result.failed.isEmpty)
                                state.refreshEnvironment()
                                model.scan()
                            }
                        } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(.glassPill).controlSize(.large)
                    }
                    if count > 0 {
                        Button("View History") { state.selection = .history }.buttonStyle(.reviewLink)
                    }
                }
                .padding(.top, 4)
                if !model.recommendations.isEmpty {
                    RecommendationsPanel(title: "Still worth a look", recommendations: model.recommendations) { state.selection = $0 }
                        .frame(maxWidth: 680)
                        .padding(.top, 18)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 28)
        } dock: {
            ActionDock(center: {
                HeroActionButton(title: "Scan Again") { model.scan() }
            })
        }
    }

    // MARK: State

    private var overallProgress: Double {
        if case let .scanning(progress, _) = model.phase { progress } else { 0 }
    }

    private var currentMessage: String {
        if case let .scanning(_, message) = model.phase, !message.isEmpty { message } else { " " }
    }

    private var laneStates: [CheckupLane: CheckupOrb.LaneState] {
        var states: [CheckupLane: CheckupOrb.LaneState] = [:]
        for lane in CheckupLane.allCases {
            let progress = model.progress[lane.rawValue]?.0 ?? 0
            states[lane] = progress >= 1 ? .done(needsAttention: false) : progress > 0 ? .scanning(progress) : .waiting
        }
        return states
    }

    private var doneStates: [CheckupLane: CheckupOrb.LaneState] {
        var states: [CheckupLane: CheckupOrb.LaneState] = [:]
        for result in model.results {
            guard let lane = CheckupLane(checkID: result.checkID) else { continue }
            states[lane] = .done(needsAttention: result.needsAttention)
        }
        return states
    }

    /// A finished scan refreshes the sidebar's figures; cleaning safe junk clears the Cleanup figure.
    private func updateSidebar() {
        switch model.phase {
        case .results: state.recordCheckup(model.results)
        case let .done(_, count, _, session) where count > 0 && session != "design-preview": state.clearBadgeFigure(for: .cleanup)
        default: break
        }
    }

    private func playCue() {
        switch model.phase {
        case .scanning: SoundPlayer.shared.play(.scanStarted)
        case .results: SoundPlayer.shared.play(.scanFinished)
        case let .done(_, _, failures, _): SoundPlayer.shared.play(failures > 0 ? .error : .cleanupFinished)
        default: break
        }
    }
}

#if DEBUG
/// Debug-only launch arguments that put the home screen into a state for screenshots.
/// `-SmartCarePreview scan` starts a real scan (scans are read-only). `-SmartCarePreview done` runs that scan, then
/// shows the Done screen with sample figures; nothing is cleaned, and its Undo names a session that does not exist.
@MainActor
private enum SmartCarePreview {
    private static var started = false

    static func drive(_ model: SmartCareModel) async {
        guard !started, let mode = UserDefaults.standard.string(forKey: "SmartCarePreview") else { return }
        started = true
        model.scan()
        guard mode == "done" else { return }
        while case .scanning = model.phase { try? await Task.sleep(for: .milliseconds(200)) }
        guard case .results = model.phase else { return }
        model.phase = .done(freed: 3_482_000_000, count: 1_284, failures: 0, session: "design-preview")
    }
}
#endif

extension CheckResult {
    /// A failed check or a warning-level finding: shown with an attention badge rather than a check.
    var needsAttention: Bool {
        error != nil || recommendations.contains { $0.severity >= .warning }
    }
}

// MARK: - Layout

/// Two columns (text, orb) above a pinned action dock; the orb moves above the text when the window is narrow.
private struct SmartCareStage<Leading: View, Actions: View>: View {
    let orb: CheckupOrb
    @ViewBuilder let leading: Leading
    @ViewBuilder let actions: Actions

    var body: some View {
        DockedScroll {
            ViewThatFits(in: .horizontal) {
                columns(orbSize: 320, textWidth: 460, spacing: 56)
                columns(orbSize: 240, textWidth: 380, spacing: 36)
                VStack(spacing: 26) {
                    sized(240)
                    leading.frame(maxWidth: 460, alignment: .leading)
                }
            }
            .padding(.horizontal, 36).padding(.vertical, 24)
        } dock: {
            actions
        }
    }

    private func columns(orbSize: CGFloat, textWidth: CGFloat, spacing: CGFloat) -> some View {
        HStack(alignment: .center, spacing: spacing) {
            leading.frame(width: textWidth, alignment: .leading)
            sized(orbSize)
        }
    }

    private func sized(_ side: CGFloat) -> CheckupOrb {
        var orb = orb
        orb.size = side
        return orb
    }
}

/// Scrolling content above a pinned action dock. Content that runs past the bottom fades out just above the dock
/// rather than being cut off.
private struct DockedScroll<Content: View, Dock: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let dock: Dock

    var body: some View {
        VStack(spacing: 0) {
            CenteredScroll { content }
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 36)
                    }
                }
            dock
        }
    }
}

/// The bottom of the screen: the primary button in the middle, optional companions on either side.
private struct ActionDock<Leading: View, Center: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var center: Center
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            leading.frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 10) { center }
                .fixedSize()
            trailing.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 24)
    }
}

extension ActionDock where Leading == EmptyView, Trailing == EmptyView {
    init(@ViewBuilder center: () -> Center) {
        self.init(leading: { EmptyView() }, center: center, trailing: { EmptyView() })
    }
}

// MARK: - Pieces

private struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.eyebrow).textCase(.uppercase).tracking(1.4).foregroundStyle(.sceneSecondary)
    }
}

private struct FeatureRow: View {
    let area: Area
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            GlyphTile(symbol: area.symbol, palette: area.palette, size: 34)
                .shadow(color: area.palette.bottom.opacity(0.5), radius: 8, y: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.sceneSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AccessNotice: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.lock.fill").font(.title3).foregroundStyle(Color.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Full Disk Access is off").font(.headline)
                Text("Some places can't be checked without it.").font(.callout).foregroundStyle(.sceneSecondary)
            }
            Spacer(minLength: 8)
            Button("Turn On") { Permissions.open(.fullDiskAccess) }.buttonStyle(.glassPill)
                .accessibilityHint("Opens System Settings")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassPanel(radius: 14, tint: Color.warning)
        .accessibilityElement(children: .contain)
    }
}

private struct StorageGlance: View {
    var body: some View {
        if let disk = VolumeInfo.startup {
            let used = Double(disk.used) / Double(max(disk.total, 1))
            GlanceTile(symbol: "internaldrive.fill", title: disk.name) {
                Text("\(ByteFormat.string(disk.available)) free").font(.headline).monospacedDigit()
                CapacityBar(fraction: used, tint: used > 0.9 ? Color.danger : .white, height: 5)
                Text("of \(ByteFormat.string(disk.total))").font(.caption).foregroundStyle(.sceneSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Startup disk")
            .accessibilityValue("\(ByteFormat.string(disk.available)) free of \(ByteFormat.string(disk.total))")
        }
    }
}

private struct LastCheckupGlance: View {
    @Environment(AppState.self) private var state
    @State private var totalFreed: Int64 = 0

    var body: some View {
        GlanceTile(symbol: "clock.arrow.circlepath", title: "Last checkup") {
            Text(state.settings.lastSmartCare.map(\.relative) ?? "Not yet").font(.headline)
            Text(totalFreed > 0 ? "\(ByteFormat.string(totalFreed)) cleaned so far" : "Nothing cleaned yet")
                .font(.caption).foregroundStyle(.sceneSecondary)
        }
        .accessibilityElement(children: .combine)
        .task { totalFreed = HistoryStore.totalFreed() }
    }
}

private struct GlanceTile<Content: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.sceneSecondary).lineLimit(1)
            content
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(width: 200, alignment: .leading)
        .glassPanel(radius: 16)
    }
}

private struct LaneRow: View {
    let lane: CheckupLane
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(symbol: lane.area.symbol, palette: lane.area.palette, size: 26)
                .opacity(progress > 0 ? 1 : 0.55)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(lane.title).font(.headline).foregroundStyle(progress > 0 ? AnyShapeStyle(.scenePrimary) : AnyShapeStyle(.sceneSecondary))
                    Spacer()
                    if progress >= 1 {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Color(hex: 0x1E9E5A))
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Text(progress > 0 ? progress.formatted(.percent.precision(.fractionLength(0))) : "Waiting")
                            .font(.callout.monospacedDigit()).foregroundStyle(.sceneSecondary)
                    }
                }
                CapacityBar(fraction: progress, tint: .white, height: 4)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .animation(reduceMotion ? nil : Motion.snappy, value: progress >= 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lane.title)
        .accessibilityValue(progress >= 1 ? "Done" : progress > 0 ? "\(Int(progress * 100)) percent" : "Waiting")
    }
}

private struct ResultsHeader: View {
    let reclaimable: Int64
    let states: [CheckupLane: CheckupOrb.LaneState]

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            CheckupOrb(states: states, size: 190)
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("Scan complete")
                if reclaimable > 0 {
                    CountingText(bytes: reclaimable).font(.display)
                    Text("of safe junk is ready to clean").font(.title3).foregroundStyle(.sceneSecondary)
                } else {
                    Text("Your Mac is in good shape").font(.display).fixedSize(horizontal: false, vertical: true)
                }
                Text("Everything else below is a suggestion. Nothing is removed until you choose.")
                    .font(.callout).foregroundStyle(.sceneSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 460, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct ResultCards: View {
    let results: [CheckResult]
    let open: (Module) -> Void

    var body: some View {
        let ordered = CheckupLane.allCases.compactMap { lane in results.first { $0.checkID == lane.rawValue }.map { (lane, $0) } }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 178), spacing: 14, alignment: .top)], spacing: 14) {
            ForEach(ordered, id: \.0) { lane, result in
                ResultCard(lane: lane, result: result) { open(lane.module) }
            }
        }
    }
}

private struct ResultCard: View {
    let lane: CheckupLane
    let result: CheckResult
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    GlyphTile(symbol: lane.area.symbol, palette: lane.area.palette, size: 34)
                        .shadow(color: lane.area.palette.bottom.opacity(0.5), radius: 8, y: 3)
                    Spacer(minLength: 6)
                    status
                }
                Text(lane.title).font(.subheadline.weight(.semibold)).foregroundStyle(.sceneSecondary)
                Text(result.headline).font(.title3.weight(.semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let error = result.error {
                    Text(error).font(.caption).foregroundStyle(Color.danger).lineLimit(2)
                } else if lane == .junk, result.reclaimableBytes > 0 {
                    Label("Included in Clean", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.sceneSecondary)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text("Review")
                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                }
                .font(.callout.weight(.semibold)).foregroundStyle(.sceneSecondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 186, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.glassCard)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(lane.module.title)")
    }

    @ViewBuilder
    private var status: some View {
        if result.error != nil {
            Tag(text: "Not checked", tint: Color.danger)
        } else if result.needsAttention {
            Tag(text: "Attention", tint: Color.warning, symbol: "exclamationmark.triangle.fill")
        } else if !result.recommendations.isEmpty {
            Tag(text: Plural.count(result.recommendations.count, "tip"), tint: .white)
        } else {
            Tag(text: "All good", tint: Color.success, symbol: "checkmark")
        }
    }
}

private struct RecommendationsPanel: View {
    let title: String
    let recommendations: [Recommendation]
    let open: (Module) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.sceneTitle).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(recommendations) { recommendation in
                RecommendationRow(recommendation: recommendation) { open(recommendation.module) }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }
}

private struct RecommendationRow: View {
    let recommendation: Recommendation
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: recommendation.severity >= .warning ? "exclamationmark.triangle.fill" : "lightbulb.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(0.16), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(recommendation.title).font(.headline)
                    if !recommendation.detail.isEmpty {
                        Text(recommendation.detail).font(.callout).foregroundStyle(.sceneSecondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 10)
                HStack(spacing: 6) {
                    ModuleIcon(module: recommendation.module, size: 18)
                    Text(recommendation.module.title).font(.callout).foregroundStyle(.sceneSecondary)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.sceneTertiary)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white.opacity(hover ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .onHover { hover = $0 }
        .accessibilityHint("Opens \(recommendation.module.title)")
    }

    private var tint: Color {
        switch recommendation.severity {
        case .critical: Color.danger
        case .warning: Color.warning
        default: .white
        }
    }
}
