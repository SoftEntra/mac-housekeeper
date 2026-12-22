import SwiftUI
import CleanerKit

@MainActor
@Observable
final class PrivacyModel {
    var phase: ScanPhase = .intro
    var items: [PrivacyItem] = []
    var selection = Set<String>()
    var traces: [SystemTrace: Int64] = [:]
    var traceSelection = Set<SystemTrace>()
    var wifi: [String] = []

    var profiles: [BrowserProfile] {
        var seen = Set<String>()
        return items.map(\.profile).filter { seen.insert($0.id).inserted }
    }

    func scan() {
        phase = .scanning(progress: 0, message: "Reading browser data…")
        Task {
            let (items, traces) = await Task.detached {
                (PrivacyScanner.scan(), Dictionary(uniqueKeysWithValues: SystemTrace.allCases.map { ($0, PrivacyScanner.traceSize($0)) }))
            }.value
            self.items = items
            self.traces = traces
            self.selection = Set(items.filter { $0.category.defaultSelected && $0.category != .history }.map(\.id))
            self.traceSelection = [.quickLook]
            self.wifi = await PrivacyScanner.savedWiFiNetworks()
            phase = .results
        }
    }

    func clean(state: AppState) {
        let chosen = items.filter { selection.contains($0.id) }
        let traces = Array(traceSelection)
        phase = .working("Cleaning…")
        Task {
            do {
                var report = try await PrivacyScanner.clean(chosen, allowlist: state.settings.cookieAllowlist)
                report.merge(await PrivacyScanner.clean(traces))
                state.refreshEnvironment()
                phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: nil)
            } catch {
                state.show(error.localizedDescription, isError: true)
                phase = .results
            }
        }
    }

    func removeWiFi(_ ssid: String, state: AppState) {
        Task {
            guard let interface = await PrivacyScanner.wifiInterface() else { return }
            let result = await HelperClient.shared.removeWiFiNetwork(ssid, interface: interface)
            if result.succeeded { wifi.removeAll { $0 == ssid } }
            state.show(result.succeeded ? "Removed \(ssid)" : "Could not remove \(ssid). \(result.error)", isError: !result.succeeded)
        }
    }
}

struct PrivacyView: View {
    @Environment(AppState.self) private var state
    @State private var model = PrivacyModel()
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .privacy, headline: "Remove your browsing traces",
                            detail: "Clear history, cookies, caches and other data for each browser profile, plus recent items on your Mac.",
                            bullets: ["Browsers must be closed to clean them", "Passwords are never selected by default"]) { model.scan() }
            case let .scanning(p, m): ScanningView(title: "Looking for privacy data…", progress: p, message: m)
            case let .working(m): ScanningView(title: m, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                DoneView(freed: freed, count: count, failures: failures, session: session) { model.scan() }
            case .results: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Privacy")
    }

    private var results: some View {
        let count = model.selection.count + model.traceSelection.count
        let running = model.profiles.filter { p in PrivacyScanner.isRunning(p) && model.items.contains { $0.profile == p && model.selection.contains($0.id) } }
        return VStack(spacing: 0) {
            ModuleHeader(title: "Privacy", subtitle: "Choose what to remove for each browser.") {
                Button("Rescan") { model.scan() }
            }
            if !state.hasFullDiskAccess {
                NoticeBanner(symbol: "lock", text: "Safari data needs Full Disk Access.", buttonTitle: "Grant Access") { Permissions.open(.fullDiskAccess) }
            }
            ForEach(running) { profile in
                NoticeBanner(symbol: "exclamationmark.triangle", text: "Quit \(profile.browser) to clean its data.", buttonTitle: "Quit \(profile.browser)") {
                    Task { await RunningApps.quit(profile.bundleID); model.scan() }
                }
            }
            List {
                ForEach(model.profiles) { profile in
                    Section {
                        ForEach(model.items.filter { $0.profile == profile }) { item in
                            HStack {
                                TriStateToggle(state: model.selection.contains(item.id)) {
                                    if model.selection.contains(item.id) { model.selection.remove(item.id) } else { model.selection.insert(item.id) }
                                }
                                .accessibilityLabel(item.category.rawValue)
                                Text(item.category.rawValue)
                                if item.category == .passwords {
                                    Tag(text: "Removes saved logins", tint: .danger, symbol: "key.fill")
                                }
                                Spacer()
                                if item.count > 0 { Text(Plural.count(item.count, "item")).foregroundStyle(.secondary) }
                                if item.size > 0 { Text(ByteFormat.string(item.size)).monospacedDigit().foregroundStyle(.secondary) }
                            }
                        }
                    } header: {
                        GroupHeader(title: "\(profile.browser)\(profile.name == "Default" ? "" : " — \(profile.name)")", symbol: "globe")
                    }
                }
                Section {
                    ForEach(SystemTrace.allCases) { trace in
                        HStack {
                            TriStateToggle(state: model.traceSelection.contains(trace)) {
                                if model.traceSelection.contains(trace) { model.traceSelection.remove(trace) } else { model.traceSelection.insert(trace) }
                            }
                            .accessibilityLabel(trace.rawValue)
                            VStack(alignment: .leading) {
                                Text(trace.rawValue).fontWeight(.medium)
                                Text(trace.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let size = model.traces[trace], size > 0 { Text(ByteFormat.string(size)).monospacedDigit().foregroundStyle(.secondary) }
                        }
                    }
                } header: {
                    GroupHeader(title: "This Mac", symbol: "desktopcomputer")
                }
                if !model.wifi.isEmpty {
                    Section {
                        ForEach(model.wifi, id: \.self) { ssid in
                            HStack {
                                Image(systemName: "wifi").foregroundStyle(.secondary).frame(width: 20)
                                Text(ssid)
                                Spacer()
                                Button("Forget") { model.removeWiFi(ssid, state: state) }
                                    .disabled(state.helperStatus != .enabled)
                                    .help(state.helperStatus == .enabled ? "Remove this network" : "Needs the admin helper")
                            }
                        }
                    } header: {
                        GroupHeader(title: "Saved Wi-Fi Networks", symbol: "wifi", detail: "\(model.wifi.count)")
                    }
                }
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: 0, selectedCount: count, actionTitle: "Clean", disabled: !running.isEmpty) {
                Text("Cookie allowlist: \(state.settings.cookieAllowlist.isEmpty ? "none" : state.settings.cookieAllowlist.joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            } action: { confirming = true }
        }
        .confirmationDialog("Remove the selected privacy data?", isPresented: $confirming) {
            Button("Clean", role: .destructive) { model.clean(state: state) }
        } message: {
            Text("History and cookies are removed from the browser databases (a backup is kept in Mac Housekeeper's journal folder). You may be signed out of websites.")
        }
    }
}
