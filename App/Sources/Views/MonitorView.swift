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

    private var snapshot: SystemSnapshot { model.snapshot }
    private var memoryFraction: Double { Double(snapshot.memoryUsed) / Double(max(snapshot.memoryTotal, 1)) }
    private var diskFraction: Double { Double(snapshot.diskTotal - snapshot.diskAvailable) / Double(max(snapshot.diskTotal, 1)) }
    private var pressureColor: Color {
        switch snapshot.memoryPressure { case .normal: .success; case .warning: .warning; default: .danger }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ModuleHeader(title: "System Monitor", subtitle: "Live status of your Mac. Updates every 2 seconds.") {
                    Label {
                        Text("Up \(Duration.seconds(snapshot.uptime).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated)))")
                    } icon: {
                        Image(systemName: "clock")
                    }
                    .font(.callout).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 14, alignment: .top)], spacing: 14) {
                    MetricCard(title: "CPU", symbol: "cpu", tint: .blue,
                               value: snapshot.cpuTotal.formatted(.percent.precision(.fractionLength(0))),
                               fraction: snapshot.cpuTotal) {
                        Sparkline(values: model.cpuHistory, tint: .blue).frame(height: 44)
                        ProcessList(processes: snapshot.topCPU) { String(format: "%.0f%%", $0.cpuPercent) }
                    }
                    MetricCard(title: "Memory", symbol: "memorychip", tint: .purple,
                               value: "\(ByteFormat.memory(Int64(snapshot.memoryUsed))) of \(ByteFormat.memory(Int64(snapshot.memoryTotal)))",
                               fraction: memoryFraction) {
                        LabeledContent("Pressure") {
                            Tag(text: snapshot.memoryPressure.rawValue.capitalized, tint: pressureColor)
                        }
                        LabeledContent("Compressed", value: ByteFormat.memory(Int64(snapshot.memoryCompressed)))
                        LabeledContent("Swap", value: ByteFormat.memory(Int64(snapshot.swapUsed)))
                        ProcessList(processes: snapshot.topMemory) { ByteFormat.memory(Int64($0.memoryBytes)) }
                    }
                    MetricCard(title: "Disk", symbol: "internaldrive", tint: .teal,
                               value: "\(ByteFormat.string(snapshot.diskAvailable)) free", fraction: diskFraction) {
                        CapacityBar(fraction: diskFraction, tint: diskFraction > 0.9 ? .red : .teal, height: 7)
                        LabeledContent("Purgeable", value: ByteFormat.string(snapshot.diskPurgeable))
                        LabeledContent("Capacity", value: ByteFormat.string(snapshot.diskTotal))
                    }
                    MetricCard(title: "Network", symbol: "network", tint: .indigo,
                               value: "↓ \(rate(snapshot.networkInPerSecond))  ↑ \(rate(snapshot.networkOutPerSecond))") {
                        if let speed = model.speed {
                            LabeledContent("Download", value: String(format: "%.1f Mbps", speed.downloadMbps))
                            LabeledContent("Upload", value: String(format: "%.1f Mbps", speed.uploadMbps))
                            if let rpm = speed.responsivenessRPM { LabeledContent("Responsiveness", value: "\(rpm) RPM") }
                        }
                        if let error = model.speedError { Text(error).font(.caption).foregroundStyle(Color.danger) }
                        Button {
                            model.runSpeedTest()
                        } label: {
                            HStack(spacing: 6) {
                                if model.speedRunning { ProgressView().controlSize(.small) } else { Image(systemName: "gauge.with.needle") }
                                Text(model.speedRunning ? "Testing…" : "Run Speed Test")
                            }
                        }
                        .disabled(model.speedRunning)
                        .help("Uses macOS's built-in networkQuality tool and Apple's servers.")
                    }
                    if let battery = snapshot.battery {
                        MetricCard(title: "Battery", symbol: battery.isCharging ? "battery.100.bolt" : "battery.75", tint: .green,
                                   value: "\(battery.chargePercent)%", fraction: Double(battery.chargePercent) / 100) {
                            if let health = battery.healthPercent { LabeledContent("Health", value: "\(health)%") }
                            if let cycles = battery.cycleCount { LabeledContent("Cycles", value: "\(cycles)") }
                            if let condition = battery.condition { LabeledContent("Condition", value: condition) }
                            if let t = battery.temperatureCelsius { LabeledContent("Temperature", value: String(format: "%.1f °C", t)) }
                            if let m = battery.minutesRemaining { LabeledContent(battery.isCharging ? "Until full" : "Remaining", value: "\(m / 60)h \(m % 60)m") }
                        }
                    }
                    MetricCard(title: "Devices", symbol: "cable.connector", tint: .gray, value: "\(model.devices.count) connected") {
                        if model.devices.isEmpty { Text("No external devices").foregroundStyle(.secondary) }
                        ForEach(model.devices) { device in DeviceRow(device: device) }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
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
    var tint: Color = .accentColor
    let value: String
    /// Utilisation shown as a small ring next to the figure.
    var fraction: Double?
    @ViewBuilder var content: Content

    private var ringTint: Color {
        guard let fraction, tint != .green else { return tint }
        return fraction > 0.9 ? .danger : (fraction > 0.75 ? .warning : tint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                GlyphTile(symbol: symbol, tint: tint, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text(value).font(.figure).lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 0)
                if let fraction {
                    ZStack {
                        ProgressRing(progress: max(fraction, 0.001), tint: ringTint, lineWidth: 5)
                        Text(min(max(fraction, 0), 1), format: .percent.precision(.fractionLength(0)))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
            Divider()
            content
                .labeledContentStyle(SpreadLabeledContentStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel()
    }
}

struct ProcessList: View {
    let processes: [SystemSnapshot.ProcessUsage]
    let value: (SystemSnapshot.ProcessUsage) -> String
    @State private var quitting: SystemSnapshot.ProcessUsage?

    var body: some View {
        VStack(spacing: 6) {
            ForEach(processes) { p in
                let running = NSRunningApplication(processIdentifier: p.pid)
                HStack(spacing: 8) {
                    Group {
                        if let icon = running?.icon {
                            Image(nsImage: icon).resizable()
                        } else {
                            Image(systemName: "gearshape.fill").foregroundStyle(.tertiary)
                        }
                    }
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                    Text(p.name).lineLimit(1)
                    Spacer()
                    Text(value(p)).monospacedDigit().foregroundStyle(.secondary)
                    if let app = running, app.activationPolicy == .regular {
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
    var tint: Color = .accentColor
    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            var path = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: size.height * (1 - CGFloat(min(max(v, 0), 1))))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            var fill = path
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            context.fill(fill, with: .linearGradient(Gradient(colors: [tint.opacity(0.28), tint.opacity(0.02)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .accessibilityLabel("CPU history")
    }
}

struct DeviceRow: View {
    let device: ConnectedDevice
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.kind == .bluetooth ? "dot.radiowaves.left.and.right" : "externaldrive.fill")
                .foregroundStyle(.secondary).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name).lineLimit(1)
                if let detail = device.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if let battery = device.batteryPercent { Text("\(battery)%").monospacedDigit().foregroundStyle(.secondary) }
            if device.kind == .drive {
                Button("Eject") { try? DevicesMonitor.eject(device) }.controlSize(.small)
            }
        }
    }
}
