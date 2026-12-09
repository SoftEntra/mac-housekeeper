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

struct SmartCareView: View {
    @Environment(AppState.self) private var state
    @State private var model = SmartCareModel()

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case .scanning: scanning
            case let .working(message): ScanningView(title: message, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                VStack {
                    DoneView(freed: freed, count: count, failures: failures, session: session) { model.scan() }
                    if !model.recommendations.isEmpty { recommendationsList.frame(maxHeight: 260) }
                }
            case .results: results
            }
        }
        .navigationTitle("Smart Care")
    }

    private var intro: some View {
        ModuleIntro(module: .smartCare, headline: "Check your Mac in one click",
                    detail: "Smart Care looks for junk, security issues, startup items, app problems and clutter, then cleans only what is safe.",
                    bullets: ["Nothing is removed without your click", "Everything goes to the Trash and can be undone"],
                    buttonTitle: "Scan",
                    extra: AnyView(lastRun)) { model.scan() }
    }

    @ViewBuilder private var lastRun: some View {
        if let last = state.settings.lastSmartCare {
            Text("Last run \(last.relative) · Freed \(ByteFormat.string(HistoryStore.totalFreed())) in total")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var scanning: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Scanning your Mac…").font(.title.weight(.semibold))
            HStack(spacing: 18) {
                ForEach(model.checks, id: \.id) { check in
                    let p = model.progress[check.id]?.0 ?? 0
                    VStack(spacing: 8) {
                        ZStack {
                            Circle().stroke(.quaternary, lineWidth: 6)
                            Circle().trim(from: 0, to: p).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: p >= 1 ? "checkmark" : symbol(check.id)).font(.title2)
                        }
                        .frame(width: 72, height: 72)
                        .animation(.easeInOut, value: p)
                        Text(check.title).font(.callout)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue("\(Int(p * 100)) percent")
                }
            }
            Button("Stop") { model.cancel() }.keyboardShortcut(.cancelAction)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func symbol(_ id: String) -> String {
        switch id {
        case "junk": "trash"; case "security": "checkmark.shield"; case "performance": "speedometer"
        case "apps": "square.grid.2x2"; default: "doc.on.doc"
        }
    }

    private var results: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 20) {
                    Text(model.reclaimable > 0 ? "\(ByteFormat.string(model.reclaimable)) of safe junk found" : "Your Mac looks clean")
                        .font(.largeTitle.weight(.semibold)).padding(.top, 24)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                        ForEach(model.results, id: \.checkID) { result in
                            CheckCard(result: result)
                        }
                    }
                    .padding(.horizontal, 20)
                    if !model.recommendations.isEmpty { recommendationsList }
                }
                .padding(.bottom, 20)
            }
            HStack {
                Button("Scan Again") { model.scan() }
                Spacer()
                Text("Run cleans only safe junk. Everything else is a recommendation.").font(.caption).foregroundStyle(.secondary)
                Button("Run") { model.run(state: state) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(model.reclaimable == 0)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(.bar)
        }
    }

    private var recommendationsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recommendations").font(.headline)
            ForEach(model.recommendations) { rec in
                Button {
                    state.selection = rec.module
                } label: {
                    HStack {
                        Image(systemName: rec.severity >= .warning ? "exclamationmark.triangle.fill" : "lightbulb")
                            .foregroundStyle(rec.severity == .critical ? Color.danger : (rec.severity == .warning ? Color.warning : .accentColor))
                        VStack(alignment: .leading) {
                            Text(rec.title)
                            if !rec.detail.isEmpty { Text(rec.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        Spacer()
                        Text("Review").foregroundStyle(.tint)
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }
}

private struct CheckCard: View {
    let result: CheckResult
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(result.title).font(.headline)
            Text(result.headline).font(.title3.weight(.semibold))
                .foregroundStyle(result.recommendations.contains { $0.severity >= .warning } ? Color.warning : .primary)
            if let error = result.error {
                Text(error).font(.caption).foregroundStyle(Color.danger)
            } else {
                Text(result.recommendations.isEmpty ? "No action needed" : Plural.count(result.recommendations.count, "suggestion"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
