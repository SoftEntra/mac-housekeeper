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
            state.finished(report, module: .spaceLens, summary: "Space Lens cleanup")
            state.show("Moved \(Plural.count(report.removedCount, "item")) to the Trash (\(ByteFormat.string(report.freedBytes)))")
            phase = .results
        }
    }
}

struct SpaceLensView: View {
    @Environment(AppState.self) private var state
    @State private var model = SpaceLensModel()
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
        .navigationTitle("Space Lens")
    }

    private var intro: some View {
        CenteredScroll { introContent }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                _ = providers.first?.loadObject(ofClass: URL.self) { url, _ in
                    if let url { Task { @MainActor in model.scan(url) } }
                }
                return true
            }
    }

    private var introContent: some View {
        VStack(spacing: 20) {
            Image(systemName: Module.spaceLens.symbol).font(.system(size: 64, weight: .light)).foregroundStyle(.tint)
            Text("See what takes up space").font(.largeTitle.weight(.semibold))
            Text("Build an interactive map of a disk or folder, sorted by size.").font(.title3).foregroundStyle(.secondary)
            VStack(spacing: 10) {
                ForEach(model.volumes) { volume in
                    Button { model.scan(volume.url) } label: {
                        HStack {
                            Image(systemName: volume.url.path == "/" ? "internaldrive" : "externaldrive")
                            VStack(alignment: .leading) {
                                Text(volume.name).font(.headline)
                                ProgressView(value: Double(volume.used), total: Double(max(volume.total, 1)))
                                Text("\(ByteFormat.string(volume.used)) used · \(ByteFormat.string(volume.available)) free · \(ByteFormat.string(volume.purgeable)) purgeable")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 380).padding(10)
                    }
                    .buttonStyle(.bordered)
                    // A ProgressView inside a button label hides the button from VoiceOver; describe it explicitly.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(volume.name)
                    .accessibilityValue("\(ByteFormat.string(volume.available)) free of \(ByteFormat.string(volume.total))")
                    .accessibilityHint("Scans this disk")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.scan(volume.url) }
                }
                HStack {
                    Button("Scan Home Folder") { model.scan(PathUtils.home) }
                    Button("Choose Folder…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let url = panel.url { model.scan(url) }
                    }
                }
            }
        }
        .padding(40)
    }

    private var results: some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(model.breadcrumbs) { node in
                            Button(node.parent == nil ? node.path : node.name) { model.current = node; model.hovered = nil }
                                .buttonStyle(.link)
                            if node !== model.breadcrumbs.last { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) }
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
            .padding(.horizontal, 20).padding(.vertical, 10)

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
                Text(model.hovered?.name ?? node.name).font(.headline).lineLimit(1).truncationMode(.middle)
                let shown = model.hovered ?? node
                Text(shown.isDirectory ? "\(ByteFormat.string(shown.size)) · \(Plural.count(shown.fileCount, "file"))"
                                       : "\(ByteFormat.string(shown.size)) · File")
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            List {
                ForEach(node.sortedChildren) { child in
                    HStack {
                        TriStateToggle(state: model.selection.contains(child)) { model.toggle(child) }
                            .disabled(!SafetyGuard.isAllowed(child.url))
                        Image(systemName: child.isDirectory ? "folder.fill" : "doc.fill")
                            .foregroundStyle(child.isInaccessible ? Color.warning : (child.isDirectory ? Color.accentColor : Color.secondary))
                        VStack(alignment: .leading) {
                            Text(child.name).lineLimit(1).truncationMode(.middle)
                            ProgressView(value: Double(child.size), total: Double(max(node.size, 1))).controlSize(.mini)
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
                        if model.selection.contains(seg.node) { fill = .red.opacity(0.8) } else if model.hovered === seg.node { fill = fill.opacity(0.6) }
                        context.fill(path, with: .color(fill))
                    }
                }
                VStack(spacing: 2) {
                    Text(root.name).font(.headline).lineLimit(1).frame(maxWidth: ring * 1.8)
                    Text(ByteFormat.string(root.size)).font(.title3.monospacedDigit())
                    if root.parent != nil { Text("Click to go up").font(.caption2).foregroundStyle(.secondary) }
                }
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
