import SwiftUI
import CleanerKit

@MainActor
@Observable
final class SpaceLensModel {
    var phase: ScanPhase = .intro
    var root: DiskNode?
    var current: DiskNode?
    var hovered: DiskNode?
    var selection = Set<DiskNode>()
    var target: URL = URL(fileURLWithPath: "/")
    var scannedAt: Date?
    var showList = false
    var version = 0
    private var task: Task<Void, Never>?

    var volumes: [VolumeInfo] { VolumeInfo.mounted() }

    /// Opens the cached map when one exists; `fresh` forces a new scan.
    func scan(_ url: URL, fresh: Bool = false) {
        target = url
        selection = []
        if !fresh, let (cached, date) = DiskScanCache.load(for: url) {
            root = cached
            current = cached
            scannedAt = date
            phase = .results
            return
        }
        phase = .scanning(progress: 0, message: url.path)
        task = Task {
            let node = await DiskAnalyzer().scan(url) { p in
                Task { @MainActor in
                    self.phase = .scanning(progress: 0, message: "\(p.filesScanned.formatted()) files · \(p.currentPath)")
                }
            }
            guard !Task.isCancelled else { return }
            root = node
            current = node
            scannedAt = Date()
            phase = .results
            saveCache()
        }
    }

    func saveCache() {
        guard let root else { return }
        let target = self.target
        Task.detached(priority: .background) { DiskScanCache.save(root, for: target) }
    }

    /// Rescans one folder in place.
    func rescan(_ node: DiskNode) {
        phase = .working("Rescanning \(node.name)…")
        Task {
            await DiskAnalyzer().rescan(node)
            version += 1
            phase = .results
            saveCache()
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    var breadcrumbs: [DiskNode] {
        var nodes: [DiskNode] = []
        var node = current
        while let n = node { nodes.insert(n, at: 0); node = n.parent }
        return nodes
    }

    func toggle(_ node: DiskNode) {
        if selection.contains(node) { selection.remove(node) } else { selection.insert(node) }
    }

    func removeSelected(state: AppState) {
        // When a folder and something inside it are both selected, removing the folder covers both.
        // Trashing the inner item as well would fail (it is already gone) and be reported as an error.
        let nodes = selection.filter { node in
            var ancestor = node.parent
            while let a = ancestor {
                if selection.contains(a) { return false }
                ancestor = a.parent
            }
            return true
        }
        let items = nodes.map { FileItem(url: $0.url, size: $0.size, isDirectory: $0.isDirectory) }
        phase = .working("Moving to Trash…")
        Task {
            let report = await CleanupExecutor().execute([CleanupRequest(items: items, ruleID: "spacelens")], label: "spacelens")
            let failed = Set(report.failures.map(\.path))
            for node in nodes where !failed.contains(node.path) { node.detach() }
            selection = []
            version += 1
            saveCache()
            state.finished(report, module: .spaceLens, summary: "Storage Map cleanup")
            state.show("Moved \(Plural.count(report.removedCount, "item")) to the Trash (\(ByteFormat.string(report.freedBytes)))")
            phase = .results
        }
    }
}

struct SpaceLensView: View {
    @Environment(AppState.self) private var state
    @State private var model = SpaceLensModel()
    @State private var targeted = false
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case let .scanning(_, message):
                ScanningView(title: "Building storage map…", progress: nil, message: message) { model.cancel() }
            case let .working(message):
                ScanningView(title: message, progress: nil, message: "")
            default: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Storage Map")
    }

    private var intro: some View {
        CenteredScroll { introContent }
            .background(IntroBackdrop(hue: Module.spaceLens.hue))
            .overlay {
                if targeted {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.accentColor.opacity(0.06))
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                    }
                    .padding(12).allowsHitTesting(false)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                _ = providers.first?.loadObject(ofClass: URL.self) { url, _ in
                    if let url { Task { @MainActor in model.scan(url) } }
                }
                return true
            }
    }

    private var introContent: some View {
        VStack(spacing: 20) {
            ModuleArtwork(module: .spaceLens)
            Text("See what takes up space").font(.hero).accessibilityAddTraits(.isHeader)
            Text("Choose a disk or drop a folder here to map its contents by size.").font(.title3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 10) {
                ForEach(model.volumes) { volume in
                    Button { model.scan(volume.url) } label: {
                        let used = Double(volume.used) / Double(max(volume.total, 1))
                        HStack(spacing: 14) {
                            GlyphTile(symbol: volume.url.path == "/" ? "internaldrive.fill" : "externaldrive.fill", tint: .teal, size: 40)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(volume.name).font(.headline)
                                    Spacer()
                                    Text("\(ByteFormat.string(volume.available)) free").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                CapacityBar(fraction: used, tint: used > 0.9 ? .red : .teal, height: 6)
                                Text("\(ByteFormat.string(volume.used)) used of \(ByteFormat.string(volume.total)) · \(ByteFormat.string(volume.purgeable)) purgeable")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Image(systemName: "chevron.right").font(.callout.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .frame(width: 440).padding(15)
                    }
                    .buttonStyle(ReviewStyle(tint: .teal))
                    // A ProgressView inside a button label hides the button from VoiceOver; describe it explicitly.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(volume.name)
                    .accessibilityValue("\(ByteFormat.string(volume.available)) free of \(ByteFormat.string(volume.total))")
                    .accessibilityHint("Scans this disk")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.scan(volume.url) }
                }
                HStack(spacing: 10) {
                    Button { model.scan(PathUtils.home) } label: { Label("Scan Home Folder", systemImage: "house") }
                    Button {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let url = panel.url { model.scan(url) }
                    } label: { Label("Choose Folder…", systemImage: "folder") }
                }
                .controlSize(.large)
                .buttonBorderShape(.capsule)
                .padding(.top, 4)
            }
        }
        .padding(40)
    }

    private var results: some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(model.breadcrumbs) { node in
                            let isLast = node === model.breadcrumbs.last
                            Button {
                                model.current = node; model.hovered = nil
                            } label: {
                                Label(node.parent == nil ? node.path : node.name,
                                      systemImage: node.parent == nil ? "internaldrive" : "folder.fill")
                                    .lineLimit(1)
                                    .fontWeight(isLast ? .semibold : .regular)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(isLast ? Color.accentColor.opacity(0.12) : Color.clear, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(isLast ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            if !isLast { Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary) }
                        }
                    }
                }
                Spacer()
                if let date = model.scannedAt { Text("Scanned \(date.relative)").font(.caption).foregroundStyle(.secondary) }
                Picker("View", selection: $model.showList) {
                    Image(systemName: "circle.circle").tag(false).accessibilityLabel("Map")
                    Image(systemName: "list.bullet").tag(true).accessibilityLabel("List")
                }
                .pickerStyle(.segmented).frame(width: 90).labelsHidden()
                Button { if let parent = model.current?.parent { model.current = parent } } label: {
                    Label("Enclosing Folder", systemImage: "arrow.up")
                }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(model.current?.parent == nil)
                .help("Enclosing Folder (⌘↑)")
                Button("Rescan") { model.scan(model.target, fresh: true) }
                Button("New Scan") { model.phase = .intro }
            }
            .padding(.horizontal, Metrics.gutter).padding(.vertical, 10)
            .background(HeaderBackdrop(hue: Module.spaceLens.hue))
            Divider()

            if let current = model.current {
                HSplitView {
                    Group {
                        if model.showList {
                            DiskOutline(root: current, model: model)
                        } else {
                            SunburstView(root: current, model: model)
                                .padding(20)
                        }
                    }
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                    DiskChildrenList(node: current, model: model)
                        .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
                }
            }
            ActionBar(selectedBytes: model.selection.reduce(0) { $0 + $1.size }, selectedCount: model.selection.count,
                      actionTitle: "Move to Trash") {
                if !model.selection.isEmpty { Button("Deselect All") { model.selection = [] } }
            } action: { confirming = true }
        }
        .confirmRemoval(isPresented: $confirming, count: model.selection.count, bytes: model.selection.reduce(0) { $0 + $1.size }) {
            model.removeSelected(state: state)
        }
    }
}

/// Right-hand list of the current folder's children.
struct DiskChildrenList: View {
    let node: DiskNode
    let model: SpaceLensModel

    private func open(_ child: DiskNode) {
        if child.isDirectory && !child.children.isEmpty { model.current = child }
    }

    var body: some View {
        let _ = model.version
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.hovered?.name ?? node.name).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                let shown = model.hovered ?? node
                Text(shown.isDirectory ? "\(ByteFormat.string(shown.size)) · \(Plural.count(shown.fileCount, "file"))"
                                       : "\(ByteFormat.string(shown.size)) · File")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(14)
            List {
                ForEach(node.sortedChildren) { child in
                    HStack {
                        TriStateToggle(state: model.selection.contains(child)) { model.toggle(child) }
                            .disabled(!SafetyGuard.isAllowed(child.url))
                        Image(systemName: child.isDirectory ? "folder.fill" : "doc.fill")
                            .foregroundStyle(child.isInaccessible ? Color.warning : (child.isDirectory ? Color.accentColor : Color.secondary))
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(child.name).lineLimit(1).truncationMode(.middle)
                            CapacityBar(fraction: Double(child.size) / Double(max(node.size, 1)), tint: .teal, height: 3)
                        }
                        Text(ByteFormat.string(child.size)).monospacedDigit().foregroundStyle(.secondary)
                        if child.isDirectory && !child.children.isEmpty {
                            Button { open(child) } label: { Label("Open \(child.name)", systemImage: "chevron.right").labelStyle(.iconOnly) }
                                .buttonStyle(.borderless)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { open(child) }
                    .accessibilityAction(named: "Open folder") { open(child) }
                    .contextMenu {
                        FileActions(url: child.url)
                        if child.isDirectory { Button("Rescan Folder") { model.rescan(child) } }
                    }
                    .help(child.isInaccessible ? "Not readable. Grant Full Disk Access to scan it." : child.path)
                }
                if node.smallFilesCount > 0 {
                    HStack {
                        Image(systemName: "doc.on.doc").foregroundStyle(.secondary)
                        Text("\(node.smallFilesCount.formatted()) smaller files").foregroundStyle(.secondary)
                        Spacer()
                        Text(ByteFormat.string(node.smallFilesSize)).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.inset)
        }
    }
}

/// Accessible outline view of the tree.
struct DiskOutline: View {
    let root: DiskNode
    let model: SpaceLensModel

    var body: some View {
        let _ = model.version
        List {
            OutlineGroup(root.sortedChildren, children: \.optionalChildren) { node in
                HStack {
                    Image(systemName: node.isDirectory ? "folder" : "doc")
                    Text(node.name).lineLimit(1)
                    Spacer()
                    Text(ByteFormat.string(node.size)).monospacedDigit().foregroundStyle(.secondary)
                }
                .contextMenu { FileActions(url: node.url) }
            }
        }
    }
}

extension DiskNode {
    var optionalChildren: [DiskNode]? { children.isEmpty ? nil : sortedChildren }
}

/// Interactive sunburst map drawn with Canvas.
struct SunburstView: View {
    let root: DiskNode
    let model: SpaceLensModel
    private let maxDepth = 5

    struct Segment {
        let node: DiskNode
        let depth: Int
        let start: Double   // radians
        let end: Double
    }

    private func segments() -> [Segment] {
        var result: [Segment] = []
        func walk(_ node: DiskNode, depth: Int, start: Double, end: Double) {
            guard depth <= maxDepth, node.size > 0 else { return }
            var angle = start
            let span = end - start
            for child in node.sortedChildren {
                let childSpan = span * Double(child.size) / Double(max(node.size, 1))
                if childSpan < 0.008 { break }   // merge tiny items (≈0.5°)
                result.append(Segment(node: child, depth: depth, start: angle, end: angle + childSpan))
                if child.isDirectory { walk(child, depth: depth + 1, start: angle, end: angle + childSpan) }
                angle += childSpan
            }
        }
        walk(root, depth: 1, start: -.pi / 2, end: 3 * .pi / 2)
        return result
    }

    private func color(_ seg: Segment) -> Color {
        let hue = ((seg.start + seg.end) / 2 + .pi / 2) / (2 * .pi)
        return Color(hue: hue, saturation: 0.55 - Double(seg.depth) * 0.05, brightness: 0.95 - Double(seg.depth) * 0.06)
    }

    var body: some View {
        let _ = model.version
        let segs = segments()
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let ring = size / 2 / CGFloat(maxDepth + 1)
            ZStack {
                Canvas { context, _ in
                    for seg in segs {
                        let inner = ring * CGFloat(seg.depth)
                        let outer = inner + ring - 1.5
                        var path = Path()
                        path.addArc(center: center, radius: outer, startAngle: .radians(seg.start), endAngle: .radians(seg.end), clockwise: false)
                        path.addArc(center: center, radius: inner, startAngle: .radians(seg.end), endAngle: .radians(seg.start), clockwise: true)
                        path.closeSubpath()
                        var fill = color(seg)
                        let hovered = model.hovered === seg.node
                        if model.selection.contains(seg.node) { fill = .red.opacity(0.8) } else if hovered { fill = fill.opacity(0.7) }
                        context.fill(path, with: .color(fill))
                        if hovered { context.stroke(path, with: .color(.primary.opacity(0.55)), lineWidth: 1.5) }
                    }
                }
                Circle().fill(Color(nsColor: .controlBackgroundColor))
                    .frame(width: ring * 2 - 6, height: ring * 2 - 6)
                    .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
                    .position(center)
                VStack(spacing: 2) {
                    Text(root.name).font(.headline).lineLimit(1).frame(maxWidth: ring * 1.7)
                    Text(ByteFormat.string(root.size)).font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                    if root.parent != nil {
                        Label("Up", systemImage: "arrow.up").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .position(center)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(point): model.hovered = hit(point, center: center, ring: ring, segs: segs)
                case .ended: model.hovered = nil
                }
            }
            .gesture(SpatialTapGesture().onEnded { value in
                let distance = hypot(value.location.x - center.x, value.location.y - center.y)
                if distance < ring, let parent = root.parent { model.current = parent; return }
                if let node = hit(value.location, center: center, ring: ring, segs: segs) {
                    if node.isDirectory && !node.children.isEmpty { model.current = node } else { model.toggle(node) }
                }
            })
            .accessibilityElement()
            .accessibilityLabel("Storage map of \(root.name), \(ByteFormat.string(root.size))")
            .accessibilityValue(root.sortedChildren.prefix(5).map { "\($0.name) \(ByteFormat.string($0.size))" }.joined(separator: ", "))
        }
    }

    private func hit(_ p: CGPoint, center: CGPoint, ring: CGFloat, segs: [Segment]) -> DiskNode? {
        let dx = p.x - center.x, dy = p.y - center.y
        let distance = hypot(dx, dy)
        let depth = Int(distance / ring)
        guard depth >= 1 else { return nil }
        var angle = atan2(dy, dx)
        if angle < -.pi / 2 { angle += 2 * .pi }
        return segs.first { $0.depth == depth && Double(angle) >= $0.start && Double(angle) < $0.end }?.node
    }
}
