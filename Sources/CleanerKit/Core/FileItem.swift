import Foundation

/// A file or folder found by a scanner, with its on-disk (allocated) size.
public struct FileItem: Identifiable, Hashable, Sendable, Codable {
    public var id: String { path }
    public let url: URL
    /// `url.path`, stored: ids and selections use it constantly and `URL.path` re-decodes on each call.
    public let path: String
    public let size: Int64
    public let modified: Date?
    public let accessed: Date?
    public let isDirectory: Bool

    public init(url: URL, size: Int64, modified: Date? = nil, accessed: Date? = nil, isDirectory: Bool = false) {
        self.url = url
        self.path = url.path
        self.size = size
        self.modified = modified
        self.accessed = accessed
        self.isDirectory = isDirectory
    }

    private enum CodingKeys: String, CodingKey { case url, size, modified, accessed, isDirectory }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(url: try c.decode(URL.self, forKey: .url), size: try c.decode(Int64.self, forKey: .size),
                  modified: try c.decodeIfPresent(Date.self, forKey: .modified),
                  accessed: try c.decodeIfPresent(Date.self, forKey: .accessed),
                  isDirectory: try c.decode(Bool.self, forKey: .isDirectory))
    }

    public static func == (l: FileItem, r: FileItem) -> Bool {
        l.path == r.path && l.size == r.size && l.modified == r.modified && l.accessed == r.accessed
            && l.isDirectory == r.isDirectory && l.url == r.url
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(path); hasher.combine(size) }
    public var name: String { url.lastPathComponent }

    /// Builds an item by reading metadata and measuring the allocated size.
    public static func make(_ url: URL) -> FileItem? {
        guard let values = try? url.resourceValues(forKeys: [
            .isDirectoryKey, .contentModificationDateKey, .contentAccessDateKey, .isSymbolicLinkKey,
        ]) else { return nil }
        let isDir = (values.isDirectory ?? false) && !(values.isSymbolicLink ?? false)
        let size = FileSizer.allocatedSize(of: url)
        return FileItem(url: url, size: size, modified: values.contentModificationDate,
                        accessed: values.contentAccessDate, isDirectory: isDir)
    }
}

public extension Collection where Element == FileItem {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
}

/// Human-readable byte formatting (allocated sizes, base 10 like Finder).
/// "1 item", "2 items", "1,234 items".
public enum Plural {
    public static func count(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n.formatted()) \(n == 1 ? singular : (plural ?? singular + "s"))"
    }
}

public enum ByteFormat {
    public static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// RAM is sold and reported in binary units (16 GB = 16 GiB), unlike disk sizes.
    public static func memory(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
    }
}
