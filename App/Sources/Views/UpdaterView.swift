import SwiftUI
import CleanerKit

@MainActor
@Observable
final class UpdaterModel {
    var phase: ScanPhase = .intro
    var updates: [AppUpdate] = []
    var selection = Set<String>()
    var installing: [String: String] = [:]

    func check() {
        phase = .scanning(progress: 0, message: "Finding apps…")
        Task {
            let apps = await AppInventory.scan(measureSizes: false)
            updates = await UpdateChecker().check(apps) { f, m in Task { @MainActor in self.phase = .scanning(progress: f, message: m) } }
            selection = Set(updates.filter { $0.source == .sparkle || $0.source == .homebrew }.map(\.id))
            phase = .results
        }
    }

    func install(_ list: [AppUpdate], state: AppState) {
        Task {
            for update in list {
                if update.source == .appStore {
                    NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!)
                    continue
                }
                if update.source == .github {
                    if let url = update.releaseNotesURL { NSWorkspace.shared.open(url) }
                    continue
                }
                installing[update.id] = "Installing…"
                do {
                    let message = try await UpdateInstaller().install(update) { _, m in
                        Task { @MainActor in self.installing[update.id] = m }
                    }
                    installing[update.id] = nil
                    updates.removeAll { $0.id == update.id }
                    state.show(message)
                } catch {
                    installing[update.id] = nil
                    state.show("\(update.app.name): \(error.localizedDescription)")
                    if update.source == .sparkle { NSWorkspace.shared.open(update.app.url) }
                }
            }
        }
    }

    func ignore(_ update: AppUpdate, allVersions: Bool, state: AppState) {
        state.settings.ignoredUpdates[update.app.bundleID] = allVersions ? "*" : update.newVersion
        updates.removeAll { $0.id == update.id }
    }
}

struct UpdaterView: View {
    @Environment(AppState.self) private var state
    @State private var model = UpdaterModel()

    var body: some View {
        Group {
            if !state.settings.updateChecksEnabled {
                optIn
            } else {
                switch model.phase {
                case .intro:
                    ModuleIntro(module: .updater, headline: "Keep your apps up to date",
                                detail: "Check every app for updates from its own update feed, the App Store, Homebrew or GitHub.",
                                buttonTitle: "Check for Updates") { model.check() }
                case let .scanning(p, m): ScanningView(title: "Checking for updates…", progress: p, message: m)
                default: results
                }
            }
        }
        .navigationTitle("Updater")
    }

    private var optIn: some View {
        @Bindable var state = state
        return ModuleIntro(module: .updater, headline: "Update checks are off",
                           detail: "Checking for updates contacts these servers: \(UpdateChecker.contactedHosts.joined(separator: ", ")). Only app versions and bundle identifiers are sent.",
                           buttonTitle: "Turn On Update Checks") {
            state.settings.updateChecksEnabled = true
            model.check()
        }
    }

    private var results: some View {
        let selected = model.updates.filter { model.selection.contains($0.id) }
        return VStack(spacing: 0) {
            ModuleHeader(title: model.updates.isEmpty ? "All apps are up to date" : "\(Plural.count(model.updates.count, "update")) available",
                         subtitle: "Downloads are verified (signature and developer) before installing.") {
                Button("Check Again") { model.check() }
            }
            List(model.updates) { update in
                HStack(alignment: .top) {
                    TriStateToggle(state: model.selection.contains(update.id)) {
                        if model.selection.contains(update.id) { model.selection.remove(update.id) } else { model.selection.insert(update.id) }
                    }
                    Image(nsImage: update.app.icon).resizable().frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(update.app.name).font(.headline)
                        Text("\(update.app.version) → \(update.newVersion) · \(update.source.rawValue)\(update.downloadSize.map { " · \(ByteFormat.string($0))" } ?? "")")
                            .foregroundStyle(.secondary)
                        if let notes = update.releaseNotes, !notes.isEmpty {
                            Text(notes.strippingHTML).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        }
                        if let status = model.installing[update.id] { Text(status).font(.caption).foregroundStyle(.tint) }
                    }
                    Spacer()
                    Menu {
                        if let url = update.releaseNotesURL { Button("Release Notes") { NSWorkspace.shared.open(url) } }
                        Button("Skip This Version") { model.ignore(update, allVersions: false, state: state) }
                        Button("Ignore App") { model.ignore(update, allVersions: true, state: state) }
                    } label: { Label("More actions for \(update.app.name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
                    .menuStyle(.borderlessButton).fixedSize()
                    Button(update.source == .appStore ? "App Store" : (update.source == .github ? "Download" : "Update")) {
                        model.install([update], state: state)
                    }
                    .disabled(model.installing[update.id] != nil)
                }
                .padding(.vertical, 4)
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: 0, selectedCount: selected.count, actionTitle: "Update Selected", destructive: false) {
                model.install(selected, state: state)
            }
        }
    }
}

extension String {
    var strippingHTML: String {
        replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
