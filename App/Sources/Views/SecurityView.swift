import SwiftUI
import CleanerKit

@MainActor
@Observable
final class SecurityModel {
    var phase: ScanPhase = .intro
    var level: ScanLevel = .normal
    var findings: [SecurityFinding] = []
    var showInfo = false
    private var task: Task<Void, Never>?

    func scan() {
        phase = .scanning(progress: 0, message: "")
        task = Task {
            findings = await SecurityAuditor(level: level).scan { f, m in Task { @MainActor in self.phase = .scanning(progress: f, message: m) } }
            guard !Task.isCancelled else { return }
            phase = .results
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    func quarantine(_ finding: SecurityFinding, state: AppState) {
        Task {
            let report = await SecurityAuditor.quarantine(finding)
            if report.failures.isEmpty {
                findings.removeAll { $0.id == finding.id }
                state.show("Moved to quarantine. You can restore it with Undo.")
            } else {
                state.show(report.failures.first?.reason ?? "Something went wrong.", isError: true)
            }
            state.refreshEnvironment()
        }
    }
}

struct SecurityView: View {
    @Environment(AppState.self) private var state
    @State private var model = SecurityModel()
    @State private var quarantining: SecurityFinding?

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case let .scanning(p, m): ScanningView(title: "Auditing your Mac…", progress: p, message: m) { model.cancel() }
            default: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Security Audit")
    }

    private var intro: some View {
        @Bindable var model = model
        return ModuleIntro(module: .security, headline: "Check your Mac's security",
                           detail: "Review what starts automatically, unsigned software, browser extensions, configuration profiles and system protection. Known adware is matched against open rules.",
                           extra: AnyView(VStack {
                               Picker("Scan level", selection: $model.level) {
                                   ForEach(ScanLevel.allCases) { Text($0.rawValue).tag($0) }
                               }
                               .pickerStyle(.segmented).frame(width: 300)
                               Text(model.level.detail).font(.callout).foregroundStyle(.secondary)
                               Label("This is an audit, not antivirus. macOS's built-in XProtect keeps running alongside it.", systemImage: "info.circle")
                                   .font(.caption).foregroundStyle(.secondary)
                           })) { model.scan() }
    }

    private var results: some View {
        @Bindable var model = model
        let visible = model.findings.filter { model.showInfo || $0.severity > .info }
        let threats = model.findings.filter { $0.severity == .threat }.count
        let warnings = model.findings.filter { $0.severity == .warning }.count
        let notices = model.findings.filter { $0.severity == .notice }.count
        return VStack(spacing: 0) {
            ModuleHeader(title: threats > 0 ? "\(Plural.count(threats, "known threat")) found" : "No known threats found",
                         subtitle: "\(Plural.count(warnings, "warning")) · \(Plural.count(notices, "notice"))") {
                Toggle("Show passed checks", isOn: $model.showInfo)
                Button("Scan Again") { model.scan() }
            }
            List {
                ForEach(SecurityFinding.Category.allCases, id: \.self) { category in
                    let group = visible.filter { $0.category == category }
                    if !group.isEmpty {
                        Section {
                            ForEach(group) { finding in row(finding) }
                        } header: {
                            GroupHeader(title: category.rawValue, detail: "\(group.count)")
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
        .confirmationDialog("Quarantine \(quarantining?.title ?? "")?", isPresented: Binding(get: { quarantining != nil }, set: { if !$0 { quarantining = nil } })) {
            Button("Quarantine", role: .destructive) { if let f = quarantining { model.quarantine(f, state: state) } }
        } message: {
            Text("The item is stopped and moved to Mac Housekeeper's quarantine folder, where it can't run. You can restore it with Undo.")
        }
    }

    private func row(_ finding: SecurityFinding) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon(finding.severity)).foregroundStyle(color(finding.severity)).font(.title3)
                .frame(width: 24)
                .accessibilityLabel(finding.severity == .info ? "Passed" : "\(finding.severity)".capitalized)
            VStack(alignment: .leading, spacing: 3) {
                Text(finding.title).font(.headline)
                Text(finding.detail).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                if let path = finding.path { Text(path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            }
            Spacer()
            if let path = finding.path {
                Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) } label: { Label("Reveal in Finder", systemImage: "magnifyingglass").labelStyle(.iconOnly) }
                    .buttonStyle(.borderless).help("Reveal in Finder")
            }
            if finding.isRemediable && finding.path != nil {
                Button("Quarantine") { quarantining = finding }
            }
            if finding.category == .profiles { Button("Open Profiles") { Permissions.open(.profiles) } }
        }
        .padding(.vertical, 4)
    }

    private func icon(_ s: SecurityFinding.Severity) -> String {
        switch s { case .info: "checkmark.circle.fill"; case .notice: "info.circle.fill"; case .warning: "exclamationmark.triangle.fill"; case .threat: "xmark.octagon.fill" }
    }

    private func color(_ s: SecurityFinding.Severity) -> Color {
        switch s { case .info: Color.success; case .notice: .blue; case .warning: Color.warning; case .threat: Color.danger }
    }
}
