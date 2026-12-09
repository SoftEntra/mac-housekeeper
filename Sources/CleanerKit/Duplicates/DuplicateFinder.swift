import Foundation
import CryptoKit
import Darwin

/// Thread-safe counter for progress reporting from concurrent work.
final class Counter64: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
}

/// A group of byte-identical files.
public struct DuplicateGroup: Identifiable, Sendable, Hashable {
    public let id: String          // content hash
    public let size: Int64         // size of one copy
    public var files: [FileItem]
    public var wastedBytes: Int64 { size * Int64(max(0, files.count - 1)) }
}

public enum KeepRule: String, Sendable, CaseIterable, Identifiable {
    case newest = "Keep newest", oldest = "Keep oldest", shortestPath = "Keep shortest path"
    public var id: String { rawValue }

    /// Returns the file to keep in a group.
    public func keeper(in files: [FileItem], preferredFolder: URL? = nil) -> FileItem? {
        if let preferredFolder, let preferred = files.first(where: { $0.path.hasPrefix(preferredFolder.path + "/") }) {
            return preferred
        }
        switch self {
        case .newest: return files.max { ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast) }
        case .oldest: return files.min { ($0.modified ?? .distantFuture) < ($1.modified ?? .distantFuture) }
        case .shortestPath: return files.min { ($0.path.count, $0.path) < ($1.path.count, $1.path) }
        }
    }
}

/// Staged duplicate detection: size → partial hash → full hash (docs/features/06).
public struct DuplicateFinder: Sendable {
    public var roots: [URL]
    public var minimumSize: Int64
    static let partialChunk = 64 * 1024

    public init(roots: [URL], minimumSize: Int64 = 1_048_576) {
        self.roots = roots; self.minimumSize = minimumSize
    }

    public func scan(progress: ProgressHandler? = nil) async -> [DuplicateGroup] {
        await Task.detached(priority: .userInitiated) { scanSync(progress: progress) }.value
    }

    func scanSync(progress: ProgressHandler?) -> [DuplicateGroup] {
            progress?(0, "Listing files…")
            // 1. Group by size (hard links collapsed by inode).
            var bySize: [Int64: [FileItem]] = [:]
            var seenInodes = Set<String>()
            for root in roots {
                guard let e = FileManager.default.enumerator(
                    at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey],
                    options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
                for case let url as URL in e {
                    if Task.isCancelled { return [] }
                    if url.path == PathUtils.library.path { e.skipDescendants(); continue }
                    guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]),
                          v.isRegularFile == true, v.isSymbolicLink != true, let size = v.fileSize, Int64(size) >= minimumSize else { continue }
                    var st = stat()
                    guard lstat(url.path, &st) == 0, (st.st_flags & UInt32(SF_DATALESS)) == 0 else { continue }
                    if !seenInodes.insert("\(st.st_dev):\(st.st_ino)").inserted { continue }
                    let item = FileItem(url: url, size: Int64(size), modified: v.contentModificationDate)
                    bySize[Int64(size), default: []].append(item)
                }
            }
            let sizeCandidates = bySize.values.filter { $0.count > 1 }
            let partialInput = sizeCandidates.flatMap { $0 }
            let totalCandidates = Double(max(partialInput.count, 1))

            // 2. Partial hash of every candidate, in parallel.
            let partials = Self.parallelMap(partialInput) { item -> String? in
                Self.partialHash(item.url, size: item.size)
            } onProgress: { done in
                progress?(0.1 + 0.4 * Double(done) / totalCandidates, "Comparing files…")
            }
            if Task.isCancelled { return [] }
            // Key: size + partial hash, so files of different sizes never share a group.
            var byPartial: [String: [FileItem]] = [:]
            for (item, hash) in zip(partialInput, partials) {
                guard let hash else { continue }
                byPartial["\(item.size):\(hash)", default: []].append(item)
            }

            // 3. Full hash where the partial hash did not already cover the whole file.
            var groups: [DuplicateGroup] = []
            var needFull: [FileItem] = []
            for (key, files) in byPartial where files.count > 1 {
                if files[0].size <= Int64(Self.partialChunk * 2) {
                    // Small files were hashed completely already.
                    let hash = String(key.split(separator: ":").last ?? "")
                    groups.append(DuplicateGroup(id: hash, size: files[0].size, files: files.sorted { $0.path < $1.path }))
                } else {
                    needFull += files
                }
            }
            let totalFull = Double(max(needFull.count, 1))
            let fulls = Self.parallelMap(needFull) { Self.fullHash($0.url) } onProgress: { done in
                progress?(0.5 + 0.5 * Double(done) / totalFull, "Verifying duplicates…")
            }
            if Task.isCancelled { return [] }
            var byFull: [String: [FileItem]] = [:]
            for (item, hash) in zip(needFull, fulls) {
                guard let hash else { continue }
                byFull["\(item.size):\(hash)", default: []].append(item)
            }
            for (key, files) in byFull where files.count > 1 {
                let hash = String(key.split(separator: ":").last ?? "")
                groups.append(DuplicateGroup(id: hash, size: files[0].size, files: files.sorted { $0.path < $1.path }))
            }
            progress?(1, "Done")
            return groups.sorted { $0.wastedBytes > $1.wastedBytes }
    }

    /// Maps `items` concurrently (bounded by the CPU count), preserving order. Reports progress about
    /// every 2% so the UI is not flooded with updates.
    static func parallelMap<T: Sendable, R: Sendable>(_ items: [T], _ transform: @Sendable (T) -> R?,
                                                      onProgress: @Sendable (Int) -> Void) -> [R?] {
        guard !items.isEmpty else { return [] }
        let out = UnsafeMutableBufferPointer<R?>.allocate(capacity: items.count)
        out.initialize(repeating: nil)
        defer { out.deinitialize(); out.deallocate() }
        nonisolated(unsafe) let base = out.baseAddress
        let done = Counter64()
        let step = max(1, items.count / 50)
        DispatchQueue.concurrentPerform(iterations: items.count) { i in
            base?[i] = autoreleasepool { transform(items[i]) }
            let n = done.increment()
            if n % step == 0 || n == items.count { onProgress(n) }
        }
        return Array(out)
    }

    /// SHA-256 of the first and last 64 KB (or the whole file when small).
    static func partialHash(_ url: URL, size: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        guard let head = try? handle.read(upToCount: partialChunk) else { return nil }
        hasher.update(data: head)
        if size > Int64(partialChunk * 2) {
            try? handle.seek(toOffset: UInt64(size) - UInt64(partialChunk))
            if let tail = try? handle.read(upToCount: partialChunk) { hasher.update(data: tail) }
        } else if let rest = try? handle.readToEnd() {
            hasher.update(data: rest)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Streaming SHA-256 of the whole file.
    static func fullHash(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Byte-for-byte comparison (paranoid mode before deleting).
    public static func identical(_ a: URL, _ b: URL) -> Bool {
        guard let ha = try? FileHandle(forReadingFrom: a), let hb = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? ha.close(); try? hb.close() }
        while true {
            let ca = (try? ha.read(upToCount: 1 << 20)) ?? Data()
            let cb = (try? hb.read(upToCount: 1 << 20)) ?? Data()
            if ca != cb { return false }
            if ca.isEmpty { return true }
        }
    }

    /// Default selection: everything except the keeper of each group.
    public static func autoSelect(_ groups: [DuplicateGroup], rule: KeepRule, preferredFolder: URL? = nil) -> Set<String> {
        var selected = Set<String>()
        for group in groups {
            guard let keep = rule.keeper(in: group.files, preferredFolder: preferredFolder) else { continue }
            group.files.filter { $0 != keep }.forEach { selected.insert($0.id) }
        }
        return selected
    }

    /// Ensures at least one file per group stays unselected.
    public static func validate(_ selection: Set<String>, groups: [DuplicateGroup]) -> Bool {
        groups.allSatisfy { group in group.files.contains { !selection.contains($0.id) } }
    }
}
