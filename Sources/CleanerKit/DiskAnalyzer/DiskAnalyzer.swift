import Foundation
import Darwin

/// A node of the disk usage tree. Files smaller than `DiskAnalyzer.fileNodeThreshold`
/// are aggregated into their folder's `smallFilesSize` to keep memory bounded.
public final class DiskNode: Identifiable, @unchecked Sendable, Hashable {
    public let id = UUID()
    public let name: String
    public let isDirectory: Bool
    public private(set) weak var parent: DiskNode?
    public internal(set) var size: Int64 = 0
    public internal(set) var children: [DiskNode] = []
    public internal(set) var smallFilesSize: Int64 = 0
    public internal(set) var smallFilesCount: Int = 0
    public internal(set) var fileCount: Int = 0
    public internal(set) var isInaccessible = false
    private let rootPath: String?

    init(name: String, isDirectory: Bool, parent: DiskNode?, rootPath: String? = nil) {
        self.name = name; self.isDirectory = isDirectory; self.parent = parent; self.rootPath = rootPath
    }

    public var path: String {
        if let rootPath { return rootPath }
        guard let parent else { return name }
        return (parent.path as NSString).appendingPathComponent(name)
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var sortedChildren: [DiskNode] { children.sorted { $0.size > $1.size } }

    /// Removes this node from its parent, subtracting its size from every ancestor.
    public func detach() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var ancestor: DiskNode? = parent
        while let node = ancestor {
            node.size -= size
            node.fileCount -= fileCount
            ancestor = node.parent
        }
        self.parent = nil
    }

    /// Replaces this node's subtree (used for incremental rescans).
    func replaceContents(with other: DiskNode) {
        let delta = other.size - size
        let deltaCount = other.fileCount - fileCount
        children = other.children
        children.forEach { $0.parent = self }
        smallFilesSize = other.smallFilesSize
        smallFilesCount = other.smallFilesCount
        size = other.size
        fileCount = other.fileCount
        var ancestor = parent
        while let node = ancestor {
            node.size += delta
            node.fileCount += deltaCount
            ancestor = node.parent
        }
    }

    public static func == (l: DiskNode, r: DiskNode) -> Bool { l === r }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Capacity information of a volume.
public struct VolumeInfo: Sendable, Identifiable, Hashable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let total: Int64
    public let available: Int64
    public let availableImportant: Int64
    public var used: Int64 { total - available }
    public var purgeable: Int64 { max(0, availableImportant - available) }

    public static func of(_ url: URL) -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeLocalizedNameKey]
        guard let v = try? url.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity else { return nil }
        let available = Int64(v.volumeAvailableCapacity ?? 0)
        return VolumeInfo(url: url, name: v.volumeLocalizedName ?? url.lastPathComponent, total: Int64(total),
                          available: available, availableImportant: v.volumeAvailableCapacityForImportantUsage ?? available)
    }

    public static func mounted() -> [VolumeInfo] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                        options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap(of)
    }

    public static var startup: VolumeInfo? { of(URL(fileURLWithPath: "/")) }
}

/// Fast parallel disk usage scanner (docs/features/03-space-lens.md).
public struct DiskAnalyzer: Sendable {
    public static let fileNodeThreshold: Int64 = 1_000_000

    public struct Progress: Sendable {
        public let filesScanned: Int
        public let bytesScanned: Int64
        public let currentPath: String
    }

    public var crossMounts = false
    public init(crossMounts: Bool = false) { self.crossMounts = crossMounts }

    /// Scans `root` and returns the tree. Top-level folders are scanned concurrently.
    public func scan(_ root: URL, progress: (@Sendable (Progress) -> Void)? = nil) async -> DiskNode {
        let rootNode = DiskNode(name: root.lastPathComponent, isDirectory: true, parent: nil, rootPath: root.path)
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        let stats = StatsBox()
        let rootDev = Self.device(root.path)
        // Firmlinked system volume paths that would otherwise be counted twice.
        let skip: Set<String> = root.path == "/" ? ["/System/Volumes", "/Volumes", "/dev", "/private/var/vm"] : []

        let subtrees = await withTaskGroup(of: DiskNode?.self) { group in
            for entry in entries {
                let path = (root.path as NSString).appendingPathComponent(entry)
                if skip.contains(path) { continue }
                group.addTask {
                    if Task.isCancelled { return nil }
                    return self.scanSubtree(path, name: entry, rootDev: rootDev, stats: stats, progress: progress)
                }
            }
            var nodes: [DiskNode] = []
            for await node in group { if let node { nodes.append(node) } }
            return nodes
        }

        for node in subtrees {
            if node.isDirectory || node.size >= Self.fileNodeThreshold {
                node.setParent(rootNode)
                rootNode.children.append(node)
            } else {
                rootNode.smallFilesSize += node.size
                rootNode.smallFilesCount += 1
            }
            rootNode.size += node.size
            rootNode.fileCount += node.fileCount
        }
        return rootNode
    }

    /// Rescans one folder in place and updates ancestors.
    public func rescan(_ node: DiskNode) async {
        let fresh = await scan(node.url)
        node.replaceContents(with: fresh)
    }

    private static func device(_ path: String) -> Int32 {
        var st = stat()
        return lstat(path, &st) == 0 ? st.st_dev : -1
    }

    /// Builds the subtree of one path with fts(3).
    private func scanSubtree(_ path: String, name: String, rootDev: Int32, stats: StatsBox,
                             progress: (@Sendable (Progress) -> Void)?) -> DiskNode? {
        var st = stat()
        guard lstat(path, &st) == 0 else { return nil }
        if (st.st_mode & S_IFMT) != S_IFDIR {
            let node = DiskNode(name: name, isDirectory: false, parent: nil)
            node.size = (st.st_flags & UInt32(SF_DATALESS)) != 0 ? 0 : Int64(st.st_blocks) * 512
            node.fileCount = 1
            stats.add(files: 1, bytes: node.size)
            return node
        }
        if !crossMounts && st.st_dev != rootDev { return nil }

        var options = FTS_PHYSICAL | FTS_NOCHDIR
        if !crossMounts { options |= FTS_XDEV }
        var stack: [DiskNode] = []
        var top: DiskNode?
        var seenInodes = Set<UInt64>()
        var sinceReport = 0

        path.withCString { cPath in
            var paths: [UnsafeMutablePointer<CChar>?] = [strdup(cPath), nil]
            defer { free(paths[0]) }
            guard let fts = fts_open(&paths, options, nil) else { return }
            defer { fts_close(fts) }
            while let entry = fts_read(fts) {
                if Task.isCancelled { break }
                let info = Int32(entry.pointee.fts_info)
                let entryName = Self.name(of: entry)
                switch info {
                case FTS_D:
                    let node = DiskNode(name: stack.isEmpty ? name : entryName, isDirectory: true, parent: stack.last)
                    if let s = entry.pointee.fts_statp?.pointee {
                        node.size = Int64(s.st_blocks) * 512
                        if (s.st_flags & UInt32(SF_DATALESS)) != 0 { fts_set(fts, entry, FTS_SKIP) }
                    }
                    stack.append(node)
                case FTS_DP:
                    guard let node = stack.popLast() else { continue }
                    if let parent = stack.last {
                        parent.children.append(node)
                        parent.size += node.size
                        parent.fileCount += node.fileCount
                    } else {
                        top = node
                    }
                case FTS_DNR:
                    // Unreadable directory: fts may already have reported it as FTS_D (then no FTS_DP follows).
                    let level = Int(entry.pointee.fts_level)
                    let node: DiskNode
                    if stack.count == level + 1, let pushed = stack.popLast() {
                        node = pushed
                    } else {
                        node = DiskNode(name: entryName, isDirectory: true, parent: stack.last)
                    }
                    node.isInaccessible = true
                    if let parent = stack.last { parent.children.append(node); parent.size += node.size } else { top = node }
                case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                    guard let parent = stack.last, let s = entry.pointee.fts_statp?.pointee else { continue }
                    if s.st_nlink > 1 && !seenInodes.insert(s.st_ino).inserted { continue }
                    let size = (s.st_flags & UInt32(SF_DATALESS)) != 0 ? 0 : Int64(s.st_blocks) * 512
                    parent.size += size
                    parent.fileCount += 1
                    if size >= Self.fileNodeThreshold {
                        let file = DiskNode(name: entryName, isDirectory: false, parent: parent)
                        file.size = size
                        file.fileCount = 1
                        parent.children.append(file)
                    } else {
                        parent.smallFilesSize += size
                        parent.smallFilesCount += 1
                    }
                    sinceReport += 1
                    if sinceReport >= 2000 {
                        let snapshot = stats.add(files: sinceReport, bytes: 0)
                        sinceReport = 0
                        progress?(Progress(filesScanned: snapshot.files, bytesScanned: snapshot.bytes,
                                           currentPath: String(cString: entry.pointee.fts_path)))
                    }
                default:
                    continue
                }
            }
        }
        // Close any directories left open by cancellation.
        while let node = stack.popLast() {
            if let parent = stack.last { parent.children.append(node); parent.size += node.size } else { top = node }
        }
        if let top { stats.add(files: sinceReport, bytes: top.size) }
        return top
    }
}

extension DiskAnalyzer {
    /// The entry's file name. `fts_name` is a C flexible array member, so read it via `fts_path` instead.
    static func name(of entry: UnsafeMutablePointer<FTSENT>) -> String {
        guard let path = entry.pointee.fts_path else { return "" }
        let start = Int(entry.pointee.fts_pathlen) - Int(entry.pointee.fts_namelen)
        return String(cString: path + max(0, start))
    }
}

extension DiskNode {
    func setParent(_ node: DiskNode) { parent = node }
}

private final class StatsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var files = 0
    private var bytes: Int64 = 0
    @discardableResult
    func add(files f: Int, bytes b: Int64) -> (files: Int, bytes: Int64) {
        lock.lock(); defer { lock.unlock() }
        files += f; bytes += b
        return (files, bytes)
    }
}
