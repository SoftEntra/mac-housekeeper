import SwiftUI
import CleanerKit

struct MenuBarView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @State private var model = MonitorModel.shared
    private var junk: Int64? { state.menuBarJunk?.bytes }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                MiniMetric(title: "CPU", symbol: "cpu", tint: .blue,
                           value: model.snapshot.cpuTotal.formatted(.percent.precision(.fractionLength(0))),
                           fraction: model.snapshot.cpuTotal)
                MiniMetric(title: "Memory", symbol: "memorychip", tint: .purple,
                           value: ByteFormat.memory(Int64(model.snapshot.memoryUsed)),
                           fraction: Double(model.snapshot.memoryUsed) / Double(max(model.snapshot.memoryTotal, 1)),
                           note: model.snapshot.memoryPressure == .normal ? nil : model.snapshot.memoryPressure.rawValue)
                MiniMetric(title: "Disk", symbol: "internaldrive", tint: .teal,
                           value: "\(ByteFormat.string(model.snapshot.diskAvailable)) free",
                           fraction: Double(model.snapshot.diskTotal - model.snapshot.diskAvailable) / Double(max(model.snapshot.diskTotal, 1)))
                if let b = model.snapshot.battery {
                    MiniMetric(title: "Battery", symbol: b.isCharging ? "battery.100.bolt" : "battery.75", tint: .green,
                               value: "\(b.chargePercent)%", fraction: Double(b.chargePercent) / 100,
                               note: b.healthPercent.map { "Health \($0)%" })
                } else {
                    network
                }
            }
            if model.snapshot.battery != nil { network }
            VStack(alignment: .leading, spacing: 6) {
                Text("Top apps by memory").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ProcessList(processes: Array(model.snapshot.topMemory.prefix(3))) { ByteFormat.string(Int64($0.memoryBytes)) }
            }
            if !model.devices.isEmpty {
                Divider()
                ForEach(model.devices) { DeviceRow(device: $0) }
            }
            Divider()
            VStack(spacing: 8) {
                Button { open(.junk) } label: {
                    Label(junk.map { "Clean \(ByteFormat.string($0)) of Junk" } ?? "Find Junk", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                HStack(spacing: 8) {
                    Button {
                        Task { _ = await MaintenanceTask.all.first { $0.id == "free-ram" }?.run() }
                    } label: {
                        Label("Free Up RAM", systemImage: "memorychip").frame(maxWidth: .infinity)
                    }
                    .disabled(state.helperStatus != .enabled)
                    .help("Clears the disk cache. Rarely needed.")
                    Button { model.runSpeedTest() } label: {
                        Label(model.speedRunning ? "Testing…" : "Speed Test", systemImage: "gauge.with.needle").frame(maxWidth: .infinity)
                    }
                    .disabled(model.speedRunning)
                }
            }
            .buttonBorderShape(.roundedRectangle(radius: 8))
            if let speed = model.speed {
                Text(String(format: "Internet speed: ↓ %.0f Mbps  ↑ %.0f Mbps", speed.downloadMbps, speed.uploadMbps))
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if let error = model.speedError { Text(error).foregroundStyle(Color.danger).font(.callout) }
        }
        .padding(14)
        .frame(width: 340)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .task { state.refreshMenuBarJunk() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Mac Housekeeper").font(.headline)
                Text(model.snapshot.memoryPressure == .normal ? "Your Mac is running smoothly" : "Memory pressure is high")
                    .font(.caption).foregroundStyle(model.snapshot.memoryPressure == .normal ? Color.secondary : Color.warning)
            }
            Spacer()
            Button { open(.smartCare) } label: { Label("Open Mac Housekeeper", systemImage: "macwindow").labelStyle(.iconOnly) }
                .buttonStyle(.borderless).help("Open Mac Housekeeper")
            Button { NSApp.terminate(nil) } label: { Label("Quit Mac Housekeeper", systemImage: "power").labelStyle(.iconOnly) }
                .buttonStyle(.borderless).help("Quit Mac Housekeeper")
        }
    }

    private var network: some View {
        HStack(spacing: 8) {
            GlyphTile(symbol: "network", tint: .indigo, size: 20)
            Text("Network").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text("↓ \(ByteFormat.string(Int64(model.snapshot.networkInPerSecond)))/s  ↑ \(ByteFormat.string(Int64(model.snapshot.networkOutPerSecond)))/s")
                .font(.callout.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func open(_ module: Module) {
        state.selection = module
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Compact metric used in the menu bar popover.
private struct MiniMetric: View {
    let title: String
    let symbol: String
    let tint: Color
    let value: String
    let fraction: Double
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                GlyphTile(symbol: symbol, tint: tint, size: 20)
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let note { Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
            CapacityBar(fraction: fraction, tint: tint == .green ? tint : (fraction > 0.9 ? .red : tint), height: 4)
        }
        .padding(10)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
