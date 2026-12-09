import SwiftUI
import CleanerKit

struct MenuBarView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @State private var model = MonitorModel.shared
    @State private var junk: Int64?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cleaner").font(.headline)
                Spacer()
                Button { open(.smartCare) } label: { Label("Open Cleaner", systemImage: "macwindow").labelStyle(.iconOnly) }.buttonStyle(.borderless).help("Open Cleaner")
                Button { NSApp.terminate(nil) } label: { Label("Quit Cleaner", systemImage: "power").labelStyle(.iconOnly) }.buttonStyle(.borderless).help("Quit Cleaner")
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Label("CPU", systemImage: "cpu")
                    Text(model.snapshot.cpuTotal.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                }
                GridRow {
                    Label("Memory", systemImage: "memorychip")
                    Text("\(ByteFormat.memory(Int64(model.snapshot.memoryUsed))) · \(model.snapshot.memoryPressure.rawValue)")
                        .foregroundStyle(model.snapshot.memoryPressure == .normal ? Color.primary : Color.warning)
                }
                GridRow {
                    Label("Disk", systemImage: "internaldrive")
                    Text("\(ByteFormat.string(model.snapshot.diskAvailable)) free")
                }
                GridRow {
                    Label("Network", systemImage: "network")
                    Text("↓ \(ByteFormat.string(Int64(model.snapshot.networkInPerSecond)))/s ↑ \(ByteFormat.string(Int64(model.snapshot.networkOutPerSecond)))/s")
                        .monospacedDigit()
                }
                if let b = model.snapshot.battery {
                    GridRow {
                        Label("Battery", systemImage: "battery.75")
                        Text("\(b.chargePercent)%\(b.healthPercent.map { " · health \($0)%" } ?? "")")
                    }
                }
            }
            Divider()
            Text("Top apps").font(.subheadline).foregroundStyle(.secondary)
            ProcessList(processes: Array(model.snapshot.topMemory.prefix(3))) { ByteFormat.string(Int64($0.memoryBytes)) }
            if !model.devices.isEmpty {
                Divider()
                ForEach(model.devices) { DeviceRow(device: $0) }
            }
            Divider()
            HStack {
                Button(junk.map { "Clean Junk (\(ByteFormat.string($0)))" } ?? "Find Junk") { open(.junk) }
                Spacer()
                Button("Free Up RAM") { Task { _ = await MaintenanceTask.all.first { $0.id == "free-ram" }?.run() } }
                    .disabled(state.helperStatus != .enabled)
                    .help("Clears the disk cache. Rarely needed.")
            }
            Button(model.speedRunning ? "Testing speed…" : (model.speed.map { String(format: "Speed: ↓ %.0f ↑ %.0f Mbps", $0.downloadMbps, $0.uploadMbps) } ?? "Test Internet Speed")) {
                model.runSpeedTest()
            }
            .disabled(model.speedRunning)
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .task {
            junk = await JunkHealthCheck().run { _, _ in }.reclaimableBytes
        }
    }

    private func open(_ module: Module) {
        state.selection = module
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
