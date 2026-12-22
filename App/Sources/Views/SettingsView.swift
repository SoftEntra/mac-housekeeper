import SwiftUI
import CleanerKit

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            CleanupSettings().tabItem { Label("Cleanup", systemImage: "trash") }
            ScheduleSettings().tabItem { Label("Schedule", systemImage: "calendar") }
            PrivacySettings().tabItem { Label("Privacy", systemImage: "hand.raised") }
        }
        .frame(minWidth: 580, idealWidth: 620, minHeight: 470, idealHeight: 520)
    }
}

private struct GeneralSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage("menuBarEnabled") private var menuBarEnabled = true
    @State private var helperVersion: Int?
    @State private var pinged = false

    var body: some View {
        @Bindable var state = state
        Form {
            Section("Permissions") {
                LabeledContent("Full Disk Access") {
                    HStack {
                        Text(state.hasFullDiskAccess ? "Granted" : "Not granted").foregroundStyle(state.hasFullDiskAccess ? Color.success : Color.warning)
                        Button("Open Settings") { Permissions.open(.fullDiskAccess) }
                    }
                }
                LabeledContent("Admin helper") {
                    HStack {
                        if state.helperStatus == .enabled && pinged {
                            Text(helperVersion == nil ? "Not responding" : "Running")
                                .foregroundStyle(helperVersion == nil ? Color.danger : Color.success)
                                .help(helperVersion.map { "Installed and responding (protocol v\($0))" } ?? "Installed, but the helper did not answer")
                        } else {
                            Text(state.helperStatus.title)
                        }
                        if state.helperStatus == .enabled {
                            Button("Uninstall") { Task { try? await HelperClient.shared.uninstall(); state.refreshEnvironment() } }
                        } else {
                            Button("Install") { state.installHelper() }
                        }
                    }
                }
            }
            Section("Menu Bar") {
                Toggle("Show Mac Housekeeper in the menu bar", isOn: $menuBarEnabled)
                Toggle("Alerts (low disk, memory pressure, busy apps, new login items)", isOn: $state.settings.monitorAlertsEnabled)
                Stepper("Low disk alert below \(state.settings.lowDiskThresholdGB) GB", value: $state.settings.lowDiskThresholdGB, in: 1...200)
            }
            Section {
                Toggle("Play sound effects", isOn: $state.settings.playSounds)
                    .onChange(of: state.settings.playSounds) { _, on in if on { SoundPlayer.shared.preview(.scanFinished) } }
            } header: {
                Text("Sounds")
            } footer: {
                Text(SoundPlayer.systemAllowsInterfaceSounds
                     ? "Short sounds when a scan or cleanup finishes."
                     : "Sounds are off because “Play user interface sound effects” is off in System Settings › Sound.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Expert mode (show expert rules)", isOn: $state.settings.expertMode)
            }
        }
        .formStyle(.grouped)
        .task(id: state.helperStatus) {
            helperVersion = await HelperClient.shared.ping()
            pinged = true
        }
    }
}

private struct CleanupSettings: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            Section("Removal") {
                Toggle("Delete permanently instead of moving to the Trash", isOn: $state.settings.permanentlyDelete)
                    .help("Not recommended: permanent deletion cannot be undone.")
            }
            Section("Thresholds") {
                Stepper("Large files: bigger than \(state.settings.largeFileMinimumMB) MB", value: $state.settings.largeFileMinimumMB, in: 10...10_000, step: 50)
                Stepper("Old files: not opened for \(state.settings.largeFileMinimumAgeDays) days", value: $state.settings.largeFileMinimumAgeDays, in: 30...1095, step: 30)
                Stepper("Unused apps: not opened for \(state.settings.unusedAppDays) days", value: $state.settings.unusedAppDays, in: 30...730, step: 30)
            }
            Section("Never scan these folders") {
                ForEach(state.settings.excludedPaths, id: \.self) { path in
                    HStack {
                        Text((path as NSString).abbreviatingWithTildeInPath)
                        Spacer()
                        Button { state.settings.excludedPaths.removeAll { $0 == path } } label: { Label("Remove \(path)", systemImage: "minus.circle").labelStyle(.iconOnly) }
                            .buttonStyle(.borderless)
                    }
                }
                Button("Add Folder…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true; panel.canChooseFiles = true; panel.allowsMultipleSelection = true
                    if panel.runModal() == .OK { state.settings.excludedPaths += panel.urls.map(\.path) }
                }
            }
            Section("Rules") {
                LabeledContent("Custom rules folder") {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.userRulesDirectory]) }
                }
                Text("Add YAML files in a junk/ or browsers/ subfolder to extend or override built-in rules.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ScheduleSettings: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            Section("Checkup") {
                Picker("Scan automatically", selection: $state.settings.smartCareSchedule) {
                    Text("Never").tag(CleanerSettings.Schedule.off)
                    Text("Daily").tag(CleanerSettings.Schedule.daily)
                    Text("Weekly").tag(CleanerSettings.Schedule.weekly)
                    Text("Monthly").tag(CleanerSettings.Schedule.monthly)
                }
                Toggle("Automatically clean safe junk after scheduled scans", isOn: $state.settings.autoCleanSafeJunk)
                    .help("Only items from 'safe' rules are cleaned. They go to the Trash.")
                Toggle("Run in the background when Mac Housekeeper is closed", isOn: Binding(get: { state.agentEnabled },
                                                                                     set: { state.setAgentEnabled($0) }))
                Text("Scheduled scans send a notification with the results. They pause in Low Power Mode.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let last = state.settings.lastSmartCare {
                LabeledContent("Last checkup", value: last.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .formStyle(.grouped)
        .task { _ = await Notifier.requestAuthorization() }
    }
}

private struct PrivacySettings: View {
    @Environment(AppState.self) private var state
    @State private var newDomain = ""

    var body: some View {
        @Bindable var state = state
        Form {
            Section("Network") {
                Toggle("Check apps for updates", isOn: $state.settings.updateChecksEnabled)
                Text("Contacts: \(UpdateChecker.contactedHosts.joined(separator: ", ")).").font(.caption).foregroundStyle(.secondary)
                Text("Mac Housekeeper sends no telemetry and has no account.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Keep cookies for these sites") {
                ForEach(state.settings.cookieAllowlist, id: \.self) { domain in
                    HStack {
                        Text(domain)
                        Spacer()
                        Button { state.settings.cookieAllowlist.removeAll { $0 == domain } } label: { Label("Remove \(domain)", systemImage: "minus.circle").labelStyle(.iconOnly) }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("example.com", text: $newDomain)
                    Button("Add") {
                        let domain = newDomain.trimmingCharacters(in: .whitespaces).lowercased()
                        if !domain.isEmpty, !state.settings.cookieAllowlist.contains(domain) { state.settings.cookieAllowlist.append(domain) }
                        newDomain = ""
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
