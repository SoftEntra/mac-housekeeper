import SwiftUI
import CleanerKit

@MainActor
@Observable
final class CloudModel {
    var phase: ScanPhase = .intro
    var providers: [CloudProvider] = []
    var files: [CloudFile] = []
    var selection = Set<String>()
    var providerFilter: String?
    var minimumMB = 10

    var visible: [CloudFile] { files.filter { providerFilter == nil || $0.provider == providerFilter } }

    func scan() {
        phase = .scanning(progress: 0, message: "")
        Task {
            var scanned: [CloudProvider] = []
            var all: [CloudFile] = []
            let list = CloudCleanup.providers()
            for (i, provider) in list.enumerated() {
                phase = .scanning(progress: Double(i) / Double(max(list.count, 1)), message: provider.name)
                let (p, f) = await CloudCleanup.scan(provider, minimumSize: Int64(minimumMB) * 1_000_000)
                scanned.append(p)
                all += f
            }
            providers = scanned
            files = all.sorted { $0.localSize > $1.localSize }
            selection = []
            phase = .results
        }
    }

    func evict(state: AppState) {
        let chosen = files.filter { selection.contains($0.id) }
        phase = .working("Removing local copies…")
        Task {
            let report = await CloudCleanup.evict(chosen)
            state.refreshEnvironment()
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: nil)
        }
    }
}

struct CloudView: View {
    @Environment(AppState.self) private var state
    @State private var model = CloudModel()
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .cloud, headline: "Free space used by cloud files",
                            detail: "iCloud Drive, Dropbox, Google Drive and OneDrive keep downloaded copies on your Mac. Remove the local copies and keep the files in the cloud.",
                            bullets: ["Files stay in the cloud and download again when opened", "Files you pinned to this Mac are skipped"]) { model.scan() }
            case let .scanning(p, m): ScanningView(title: "Scanning cloud folders…", progress: p, message: m)
            case let .working(m): ScanningView(title: m, progress: nil, message: "")
            case let .done(freed, count, failures, _):
                DoneView(freed: freed, count: count, failures: failures, session: nil, verb: "Freed") { model.scan() }
            case .results: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Cloud Space")
    }

    private var results: some View {
        @Bindable var model = model
        let selected = model.files.filter { model.selection.contains($0.id) }
        return VStack(spacing: 0) {
            ModuleHeader(title: "Cloud storage on this Mac", subtitle: "Showing downloaded files larger than \(model.minimumMB) MB.") {
                Button("Rescan") { model.scan() }
            }
            if model.providers.isEmpty {
                ContentUnavailableView("No cloud folders found", systemImage: "icloud.slash",
                                       description: Text("iCloud Drive and File Provider clouds (Dropbox, Google Drive, OneDrive) are supported."))
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 188), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(model.providers) { provider in
                        Button {
                            model.providerFilter = model.providerFilter == provider.name ? nil : provider.name
                        } label: {
                            let active = model.providerFilter == provider.name
                            HStack(alignment: .top, spacing: 10) {
                                GlyphTile(symbol: "icloud.fill", tint: .blue, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider.name).font(.headline)
                                    Text("\(ByteFormat.string(provider.downloadedBytes)) on this Mac").foregroundStyle(.secondary)
                                    Text("\(provider.downloadedItems.formatted()) of \(provider.totalItems.formatted()) files downloaded")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(active ? Color.accentColor : Color.secondary.opacity(0.5))
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(active ? Color.accentColor.opacity(0.1) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                        }
                        .buttonStyle(ReviewStyle())
                        .accessibilityAddTraits(model.providerFilter == provider.name ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Metrics.gutter).padding(.bottom, 10)
                List(model.visible) { file in
                    HStack {
                        TriStateToggle(state: model.selection.contains(file.id)) {
                            if model.selection.contains(file.id) { model.selection.remove(file.id) } else { model.selection.insert(file.id) }
                        }
                        .disabled(file.isPinned)
                        FileRow(url: file.url, size: file.localSize,
                                subtitle: "\(file.provider)\(file.lastOpened.map { " · opened \($0.relative)" } ?? "")\(file.isPinned ? " · pinned" : "")")
                    }
                }
                .listStyle(.inset)
                .overlay { if model.visible.isEmpty { ContentUnavailableView("No matching downloads", systemImage: "icloud") } }
            }
            ActionBar(selectedBytes: selected.reduce(0) { $0 + $1.localSize }, selectedCount: selected.count,
                      actionTitle: "Remove Downloads", destructive: false) { confirming = true }
        }
        .confirmationDialog("Remove local copies of \(Plural.count(selected.count, "file"))?", isPresented: $confirming) {
            Button("Remove Downloads") { model.evict(state: state) }
        } message: {
            Text("The files stay in your cloud storage and download again when you open them.")
        }
    }
}
