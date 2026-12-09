import Foundation
import CryptoKit

/// Persists the last Space Lens scan per folder/volume so the map opens instantly.
public enum DiskScanCache {
    struct Snapshot: Codable {
        let n: String
        let d: Bool
        let s: Int64
        let ss: Int64
        let sc: Int
        let f: Int
        let x: Bool
        let c: [Snapshot]?
    }

    struct Envelope: Codable {
        let path: String
        let date: Date
        let root: Snapshot
    }

    static func file(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.standardizedFileURL.path.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return AppPaths.cacheDirectory.appendingPathComponent("spacelens-\(digest).plist")
    }

    public static func save(_ root: DiskNode, for url: URL) {
        func snap(_ node: DiskNode) -> Snapshot {
            Snapshot(n: node.name, d: node.isDirectory, s: node.size, ss: node.smallFilesSize, sc: node.smallFilesCount,
                     f: node.fileCount, x: node.isInaccessible, c: node.children.isEmpty ? nil : node.children.map(snap))
        }
        let envelope = Envelope(path: url.path, date: Date(), root: snap(root))
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        if let data = try? encoder.encode(envelope) { try? data.write(to: file(for: url), options: .atomic) }
    }

    /// Returns the cached tree and the date it was scanned.
    public static func load(for url: URL) -> (DiskNode, Date)? {
        guard let data = try? Data(contentsOf: file(for: url)),
              let envelope = try? PropertyListDecoder().decode(Envelope.self, from: data),
              envelope.path == url.path else { return nil }
        func build(_ s: Snapshot, parent: DiskNode?, rootPath: String?) -> DiskNode {
            let node = DiskNode(name: s.n, isDirectory: s.d, parent: parent, rootPath: rootPath)
            node.size = s.s; node.smallFilesSize = s.ss; node.smallFilesCount = s.sc; node.fileCount = s.f; node.isInaccessible = s.x
            node.children = (s.c ?? []).map { build($0, parent: node, rootPath: nil) }
            return node
        }
        return (build(envelope.root, parent: nil, rootPath: url.path), envelope.date)
    }
}
