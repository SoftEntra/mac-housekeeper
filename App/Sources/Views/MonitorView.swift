import SwiftUI
import CleanerKit

/// Shared sampler used by the monitor window and the menu bar popover.
@MainActor
@Observable
final class MonitorModel {
    static let shared = MonitorModel()
    var snapshot = SystemSnapshot()
    var devices: [ConnectedDevice] = []
    var speed: SpeedTest.Result?
    var speedRunning = false
    var speedError: String?
    var cpuHistory: [Double] = []
    private var timer: Timer?
    private var observers = 0
    private let alerts = AlertEvaluator()
    private var lastAlertCheck = Date.distantPast
    private var lastDeviceRefresh = Date.distantPast

    func start() {
        observers += 1
        guard timer == nil else { return }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        observers = max(0, observers - 1)
        if observers == 0 { timer?.invalidate(); timer = nil }
    }

    private func tick() {
        Task {
            let s = await SystemMonitor.shared.sample()
            snapshot = s
            cpuHistory.append(s.cpuTotal)
            if cpuHistory.count > 60 { cpuHistory.removeFirst(cpuHistory.count - 60) }
            // Devices change rarely; refresh them every 10 seconds instead of every tick.
            if Date().timeIntervalSince(lastDeviceRefresh) > 10 {
                lastDeviceRefresh = Date()
                devices = DevicesMonitor.devices()
            }
            // The background agent handles alerts when it is enabled; otherwise the app does.
            if !AppState.shared.agentEnabled, Date().timeIntervalSince(lastAlertCheck) > 30 {
                lastAlertCheck = Date()
                for alert in await alerts.evaluate(s, settings: SettingsStore.load()) {
                    Notifier.post(id: alert.id, title: alert.title, body: alert.body)
                }
            }
        }
    }

    func runSpeedTest() {
        speedRunning = true
        speedError = nil
        Task {
            do { speed = try await SpeedTest.run() } catch { speedError = error.localizedDescription }
            speedRunning = false
        }
    }
}

struct MonitorView: View {
    @State private var model = MonitorModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ModuleHeader(title: "System Monitor", subtitle: "Live status of your Mac. Updates every 2 seconds.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 14)], spacing: 14) {
                    MetricCard(title: "CPU", symbol: "cpu", value: model.snapshot.cpuTotal.formatted(.percent.precision(.fractionLength(0)))) {
                        Sparkline(values: model.cpuHistory).frame(height: 40)
                        ProcessList(processes: model.snapshot.topCPU) { String(format: "%.0f%%", $0.cpuPercent) }
                    }
                    MetricCard(title: "Memory", symbol: "memorychip",
                               value: "\(ByteFormat.memory(Int64(model.snapshot.memoryUsed))) of \(ByteFormat.memory(Int64(model.snapshot.memoryTotal)))") {
                        LabeledContent("Pressure") {
                            Text(model.snapshot.memoryPressure.rawValue)
                                .foregroundStyle(model.snapshot.memoryPressure == .normal ? Color.success : (model.snapshot.memoryPressure == .warning ? Color.warning : Color.danger))
                        }
                        LabeledContent("Compressed", value: ByteFormat.memory(Int64(model.snapshot.memoryCompressed)))
                        LabeledContent("Swap", value: ByteFormat.memory(Int64(model.snapshot.swapUsed)))
                        ProcessList(processes: model.snapshot.topMemory) { ByteFormat.memory(Int64($0.memoryBytes)) }
                    }
                    MetricCard(title: "Disk", symbol: "internaldrive", value: "\(ByteFormat.string(model.snapshot.diskAvailable)) free") {
                        ProgressView(value: Double(model.snapshot.diskTotal - model.snapshot.diskAvailable), total: Double(max(model.snapshot.diskTotal, 1)))
                        LabeledContent("Purgeable", value: ByteFormat.string(model.snapshot.diskPurgeable))
                        LabeledContent("Capacity", value: ByteFormat.string(model.snapshot.diskTotal))
                    }
                    MetricCard(title: "Network", symbol: "network", value: "↓ \(rate(model.snapshot.networkInPerSecond))  ↑ \(rate(model.snapshot.networkOutPerSecond))") {
                        if let speed = model.speed {
                            LabeledContent("Download", value: String(format: "%.1f Mbps", speed.downloadMbps))
                            LabeledContent("Upload", value: String(format: "%.1f Mbps", speed.uploadMbps))
                            if let rpm = speed.responsivenessRPM { LabeledContent("Responsiveness", value: "\(rpm) RPM") }
                        }
                        if let error = model.speedError { Text(error).font(.caption).foregroundStyle(Color.danger) }
                        Button(model.speedRunning ? "Testing…" : "Run Speed Test") { model.runSpeedTest() }
                            .disabled(model.speedRunning)
                            .help("Uses macOS's built-in networkQuality tool and Apple's servers.")
                    }
                    if let battery = model.snapshot.battery {
                        MetricCard(title: "Battery", symbol: battery.isCharging ? "battery.100.bolt" : "battery.75", value: "\(battery.chargePercent)%") {
                            if let health = battery.healthPercent { LabeledContent("Health", value: "\(health)%") }
                            if let cycles = battery.cycleCount { LabeledContent("Cycles", value: "\(cycles)") }
                            if let condition = battery.condition { LabeledContent("Condition", value: condition) }
                            if let t = battery.temperatureCelsius { LabeledContent("Temperature", value: String(format: "%.1f °C", t)) }
                            if let m = battery.minutesRemaining { LabeledContent(battery.isCharging ? "Until full" : "Remaining", value: "\(m / 60)h \(m % 60)m") }
                        }
                    }
                    MetricCard(title: "Devices", symbol: "cable.connector", value: "\(model.devices.count) connected") {
                        if model.devices.isEmpty { Text("No external devices").foregroundStyle(.secondary) }
                        ForEach(model.devices) { device in DeviceRow(device: device) }
                    }
                }
                .padding(.horizontal, 20)
                Text("Uptime: \(Duration.seconds(model.snapshot.uptime).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated)))")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .navigationTitle("System Monitor")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func rate(_ bytesPerSecond: Double) -> String { "\(ByteFormat.string(Int64(bytesPerSecond)))/s" }
}

struct MetricCard<Content: View>: View {
    let title: String
    let symbol: String
    let value: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: symbol).font(.headline)
                Spacer()
                Text(value).font(.headline.monospacedDigit())
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct ProcessList: View {
    let processes: [SystemSnapshot.ProcessUsage]
    let value: (SystemSnapshot.ProcessUsage) -> String
    @State private var quitting: SystemSnapshot.ProcessUsage?

    var body: some View {
        VStack(spacing: 3) {
            ForEach(processes) { p in
                HStack {
                    Text(p.name).lineLimit(1)
                    Spacer()
                    Text(value(p)).monospacedDigit().foregroundStyle(.secondary)
                    if let app = NSRunningApplication(processIdentifier: p.pid), app.activationPolicy == .regular {
                        Button { app.terminate() } label: { Label("Quit \(p.name)", systemImage: "xmark.circle").labelStyle(.iconOnly) }
                            .buttonStyle(.borderless).help("Quit \(p.name)")
                    }
                }
                .font(.callout)
            }
        }
    }
}

struct Sparkline: View {
    let values: [Double]
    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            var path = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: size.height * (1 - CGFloat(min(max(v, 0), 1))))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(.accentColor), lineWidth: 1.5)
        }
        .accessibilityLabel("CPU history")
    }
}

struct DeviceRow: View {
    let device: ConnectedDevice
    var body: some View {
        HStack {
            Image(systemName: device.kind == .bluetooth ? "dot.radiowaves.left.and.right" : "externaldrive")
            VStack(alignment: .leading) {
                Text(device.name).lineLimit(1)
                if let detail = device.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if let battery = device.batteryPercent { Text("\(battery)%").monospacedDigit() }
            if device.kind == .drive {
                Button("Eject") { try? DevicesMonitor.eject(device) }.controlSize(.small)
            }
        }
    }
}
