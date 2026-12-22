import SwiftUI
import UniformTypeIdentifiers
import CleanerKit

@MainActor
@Observable
final class UninstallerModel {
    enum Tab: String, CaseIterable, Identifiable {
        case all = "All Apps", unused = "Unused", leftovers = "Leftovers", installers = "Installers"
        var id: String { rawValue }
    }
    enum SortOrder: String, CaseIterable, Identifiable {
        case name = "Name", size = "Size", lastUsed = "Last Used"
        var id: String { rawValue }
    }

    var phase: ScanPhase = .intro
    var apps: [AppInfo] = []
    var leftovers: [RelatedFile] = []
    var installers: [InstallersScanner.Installer] = []
    var tab: Tab = .all
    var sort: SortOrder = .name
    var search = ""
    var sourceFilter: AppInfo.Source?
    var selectedApp: AppInfo?
    var related: [RelatedFile] = []
    var relatedSelection = Set<String>()
    var includeBundle = true
    var fileSelection = Set<String>()
    var busy = false

    var visibleApps: [AppInfo] {
        var list = tab == .unused ? apps.filter(\.isUnused) : apps
        list = list.filter { $0.source != .apple || tab == .all }
        if let sourceFilter { list = list.filter { $0.source == sourceFilter } }
        if !search.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.bundleID.localizedCaseInsensitiveContains(search) } }
        switch sort {
        case .name: return list
        case .size: return list.sorted { $0.bundleSize > $1.bundleSize }
        case .lastUsed: return list.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        }
    }

    func scan() {
        phase = .scanning(progress: 0, message: "Finding apps…")
        Task {
            let apps = await AppInventory.scan { f, name in Task { @MainActor in self.phase = .scanning(progress: f * 0.8, message: name) } }
            self.apps = apps
            self.phase = .scanning(progress: 0.85, message: "Looking for leftovers…")
            let (leftovers, installers) = await Task.detached {
                (LeftoversScanner.scan(installed: apps), InstallersScanner.scan(installed: apps))
            }.value
            self.leftovers = leftovers
            self.installers = installers
            self.fileSelection = Set(leftovers.filter { $0.confidence == .strong }.map(\.id))
            self.phase = .results
        }
    }

    func select(_ app: AppInfo?) {
        selectedApp = app
        related = []
        guard let app else { return }
        Task {
            let files = await Task.detached { RelatedFilesFinder.find(for: app) }.value
            guard selectedApp == app else { return }
            related = files
            relatedSelection = Set(files.filter { $0.confidence == .strong }.map(\.id))
        }
    }

    func open(url: URL) {
        Task {
            if apps.isEmpty { scan() }
            if let app = AppInventory.load(url, casks: await AppInventory.homebrewCasks()) {
                tab = .all
                if !apps.contains(app) { apps.append(app) }
                if phase == .intro { phase = .results }
                select(app)
            }
        }
    }

    func uninstall(state: AppState) {
        guard let app = selectedApp else { return }
        let files = related.filter { relatedSelection.contains($0.id) }
        busy = true
        Task {
            do {
                let report = try await Uninstaller().uninstall(app, files: files, includeBundle: includeBundle)
                if includeBundle { apps.removeAll { $0 == app }; selectedApp = nil }
                state.show("\(includeBundle ? "Uninstalled" : "Reset") \(app.name) — \(ByteFormat.string(report.freedBytes)) freed"
                           + (report.failures.isEmpty ? "" : ", \(Plural.count(report.failures.count, "item")) failed"))
                state.refreshEnvironment()
                if !includeBundle { select(app) }
            } catch {
                state.show(error.localizedDescription, isError: true)
            }
            busy = false
        }
    }

    func uninstallWithHomebrew(state: AppState) {
        guard let app = selectedApp else { return }
        busy = true
        Task {
            do {
                let result = try await Uninstaller().uninstallWithHomebrew(app)
                if result.succeeded { apps.removeAll { $0 == app }; selectedApp = nil }
                state.show(result.succeeded ? "Uninstalled \(app.name) with Homebrew" : result.combined, isError: !result.succeeded)
            } catch { state.show(error.localizedDescription, isError: true) }
            busy = false
        }
    }

    func removeFiles(_ items: [FileItem], rootItems: [FileItem], label: String, state: AppState) {
        busy = true
        Task {
            var requests = [CleanupRequest(items: items, ruleID: label)]
            if !rootItems.isEmpty { requests.append(CleanupRequest(items: rootItems, ruleID: label, requiresRoot: true)) }
            let report = await CleanupExecutor().execute(requests, label: label)
            state.finished(report, module: .uninstaller, summary: label == "leftovers" ? "Removed app leftovers" : "Removed installers")
            state.show("Removed \(Plural.count(report.removedCount, "item")), \(ByteFormat.string(report.freedBytes)) freed")
            let removed = Set((items + rootItems).map(\.id))
            leftovers.removeAll { removed.contains($0.id) }
            installers.removeAll { removed.contains($0.id) }
            fileSelection.subtract(removed)
            busy = false
        }
    }
}

struct UninstallerView: View {
    @Environment(AppState.self) private var state
    @State private var model = UninstallerModel()
    @State private var confirming = false
    @State private var dropTargeted = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .uninstaller, headline: "Remove apps completely",
                            detail: "Uninstall apps with every file they spread across your Library, reset misbehaving apps, and clean leftovers of apps you already deleted.",
                            bullets: ["Drop an app here to uninstall it", "Finds preferences, caches, containers and launch agents"]) {
                    model.scan()
                }
            case let .scanning(progress, message):
                ScanningView(title: "Looking at your apps…", progress: progress, message: message)
            default:
                content
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Uninstaller")
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, url.pathExtension == "app" { Task { @MainActor in model.open(url: url) } }
                }
            }
            return true
        }
        .overlay {
            if dropTargeted {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.accentColor.opacity(0.06))
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                    Label("Drop to uninstall", systemImage: "arrow.down.app.fill")
                        .font(.title3.weight(.semibold)).foregroundStyle(.tint)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                }
                .padding(10).allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .animation(Motion.hover, value: dropTargeted)
        .onAppear {
            if let url = state.pendingUninstall { state.pendingUninstall = nil; model.open(url: url) }
        }
        .onChange(of: state.pendingUninstall) { _, url in
            if let url { state.pendingUninstall = nil; model.open(url: url) }
        }
    }

    private var content: some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            Picker("View", selection: $model.tab) {
                ForEach(UninstallerModel.Tab.allCases) { tab in
                    Text(label(for: tab)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Metrics.gutter).padding(.vertical, 12)
            .background(HeaderBackdrop(hue: Module.uninstaller.hue))

            switch model.tab {
            case .all, .unused: appsSplit
            case .leftovers: leftoversList
            case .installers: installersList
            }
        }
    }

    private func label(for tab: UninstallerModel.Tab) -> String {
        switch tab {
        case .all: "All Apps (\(model.apps.count))"
        case .unused: "Unused (\(model.apps.filter(\.isUnused).count))"
        case .leftovers: "Leftovers (\(model.leftovers.count))"
        case .installers: "Installers (\(model.installers.count))"
        }
    }

    private var appsSplit: some View {
        @Bindable var model = model
        return HSplitView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    SearchField(prompt: "Search apps", text: $model.search)
                    HStack {
                        Picker("Sort", selection: $model.sort) {
                            ForEach(UninstallerModel.SortOrder.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Source", selection: $model.sourceFilter) {
                            Text("All Sources").tag(AppInfo.Source?.none)
                            ForEach(AppInfo.Source.allCases, id: \.self) { Text($0.rawValue).tag(AppInfo.Source?.some($0)) }
                        }.labelsHidden()
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
                let apps = model.visibleApps
                List(apps, selection: Binding(get: { model.selectedApp }, set: { model.select($0) })) { app in
                    AppRow(app: app).tag(app)
                }
                .listStyle(.inset)
                .overlay { if apps.isEmpty { ContentUnavailableView("No matching apps", systemImage: "magnifyingglass") } }
            }
            .frame(minWidth: 300, idealWidth: 340)
            Group {
                if let app = model.selectedApp {
                    appDetail(app)
                } else {
                    ContentUnavailableView("Select an app", systemImage: "app.dashed", description: Text("Or drop an app onto this window."))
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func appDetail(_ app: AppInfo) -> some View {
        @Bindable var model = model
        let selectedFiles = model.related.filter { model.relatedSelection.contains($0.id) }
        let bytes = selectedFiles.reduce(Int64(0)) { $0 + $1.item.size } + (model.includeBundle ? app.bundleSize : 0)
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(nsImage: app.icon).resizable().frame(width: 64, height: 64)
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text([app.version.isEmpty ? "" : "Version \(app.version)", app.source.rawValue, app.architecture.rawValue]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .foregroundStyle(.secondary)
                    Text(app.lastUsed.map { "Last opened \($0.relative)" } ?? "Last opened: unknown").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(ByteFormat.string(app.bundleSize)).font(.figure)
                    Text("App size").font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(16)
            .background(HeaderBackdrop(hue: Module.uninstaller.hue))
            Picker("Action", selection: $model.includeBundle) {
                Text("Uninstall").tag(true)
                Text("Reset (keep app)").tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 16)
            if app.source == .apple {
                NoticeBanner(symbol: "apple.logo", text: "This app comes with macOS. Removing it may be undone by system updates.").padding(.top, 8)
            }
            List {
                if model.includeBundle {
                    HStack {
                        TriStateToggle(state: true) {}.disabled(true)
                        FileRow(url: app.url, size: app.bundleSize, subtitle: "Application")
                    }
                }
                ForEach(RelatedFile.Kind.allCases, id: \.self) { kind in
                    let files = model.related.filter { $0.kind == kind }
                    if !files.isEmpty {
                        Section {
                            ForEach(files) { file in
                                HStack {
                                    TriStateToggle(state: model.relatedSelection.contains(file.id)) {
                                        if model.relatedSelection.contains(file.id) { model.relatedSelection.remove(file.id) } else { model.relatedSelection.insert(file.id) }
                                    }
                                    FileRow(url: file.item.url, size: file.item.size)
                                    if file.confidence == .weak {
                                        Tag(text: "Name match", tint: .warning).help("Matched by name only. Check before removing.")
                                    }
                                    if file.requiresRoot { Tag(text: "Admin", symbol: "lock.fill") }
                                }
                            }
                        } header: {
                            GroupHeader(title: kind.rawValue, detail: ByteFormat.string(files.reduce(Int64(0)) { $0 + $1.item.size }))
                        }
                    }
                }
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: bytes, selectedCount: selectedFiles.count + (model.includeBundle ? 1 : 0),
                      actionTitle: model.includeBundle ? "Uninstall" : "Reset", disabled: model.busy) {
                if app.homebrewCask != nil && model.includeBundle {
                    Button("Uninstall with Homebrew") { model.uninstallWithHomebrew(state: state) }
                        .help("Runs brew uninstall --cask --zap")
                }
            } action: { confirming = true }
            .confirmationDialog(model.includeBundle ? "Uninstall \(app.name)?" : "Reset \(app.name)?", isPresented: $confirming) {
                Button(model.includeBundle ? "Uninstall" : "Reset", role: .destructive) { model.uninstall(state: state) }
            } message: {
                Text("\(ByteFormat.string(bytes)) will be moved to the Trash. The app will be quit if it is running.")
            }
        }
    }

    private var leftoversList: some View {
        let selected = model.leftovers.filter { model.fileSelection.contains($0.id) }
        return VStack(spacing: 0) {
            ModuleHeader(title: "App leftovers", subtitle: "Files of apps that are no longer installed. Weak matches are not selected.")
            List(model.leftovers) { file in
                HStack {
                    TriStateToggle(state: model.fileSelection.contains(file.id)) { toggle(file.id) }
                    FileRow(url: file.item.url, size: file.item.size, subtitle: "\(file.kind.rawValue) · \(file.item.url.deletingLastPathComponent().path)")
                    if file.confidence == .weak { Tag(text: "Unsure", tint: .warning) }
                }
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: selected.reduce(0) { $0 + $1.item.size }, selectedCount: selected.count,
                      actionTitle: "Move to Trash", disabled: model.busy) { confirming = true }
        }
        .confirmRemoval(isPresented: $confirming, count: selected.count, bytes: selected.reduce(0) { $0 + $1.item.size }) {
            model.removeFiles(selected.filter { !$0.requiresRoot }.map(\.item), rootItems: selected.filter(\.requiresRoot).map(\.item),
                              label: "leftovers", state: state)
        }
    }

    private var installersList: some View {
        let selected = model.installers.filter { model.fileSelection.contains($0.id) }
        return VStack(spacing: 0) {
            ModuleHeader(title: "Installers", subtitle: "Disk images and packages in Downloads and on the Desktop.")
            List(model.installers) { installer in
                HStack {
                    TriStateToggle(state: model.fileSelection.contains(installer.id)) { toggle(installer.id) }
                    FileRow(url: installer.item.url, size: installer.item.size,
                            subtitle: installer.matchingInstalledApp.map { "\($0) is already installed" })
                }
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: selected.reduce(0) { $0 + $1.item.size }, selectedCount: selected.count,
                      actionTitle: "Move to Trash", disabled: model.busy) { confirming = true }
        }
        .confirmRemoval(isPresented: $confirming, count: selected.count, bytes: selected.reduce(0) { $0 + $1.item.size }) {
            model.removeFiles(selected.map(\.item), rootItems: [], label: "installers", state: state)
        }
    }

    private func toggle(_ id: String) {
        if model.fileSelection.contains(id) { model.fileSelection.remove(id) } else { model.fileSelection.insert(id) }
    }
}

struct AppRow: View {
    let app: AppInfo
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).fontWeight(.medium).lineLimit(1)
                    if app.isUnused { Tag(text: "Unused", tint: .warning) }
                }
                Text([app.version, app.source.rawValue].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(ByteFormat.string(app.bundleSize)).monospacedDigit().foregroundStyle(.secondary)
        }
        .contextMenu { FileActions(url: app.url) }
        .accessibilityElement(children: .combine)
    }
}
