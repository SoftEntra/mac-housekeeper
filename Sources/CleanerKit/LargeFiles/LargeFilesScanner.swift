import Foundation
import CoreServices
import UniformTypeIdentifiers

/// Large & Old Files (docs/features/04-large-old-files.md).
public struct LargeFilesScanner: Sendable {
    public enum Kind: String, Sendable, CaseIterable, Identifiable {
        case video = "Videos", archive = "Archives", diskImage = "Disk Images", audio = "Audio",
             image = "Images", document = "Documents", other = "Other"
        public var id: String { rawValue }
        public var symbol: String {
            switch self {
            case .video: "film"; case .archive: "doc.zipper"; case .diskImage: "externaldrive"
            case .audio: "music.note"; case .image: "photo"; case .document: "doc.text"; case .other: "doc"
            }
        }

        static func of(_ url: URL) -> Kind {
            guard let type = UTType(filenameExtension: url.pathExtension) else { return .other }
            if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
            if type.conforms(to: .diskImage) || ["dmg", "iso", "img", "sparseimage", "sparsebundle", "vmdk", "qcow2", "vdi"].contains(url.pathExtension.lowercased()) { return .diskImage }
            if type.conforms(to: .archive) || ["zip", "rar", "7z", "tar", "gz", "xz", "xip"].contains(url.pathExtension.lowercased()) { return .archive }
            if type.conforms(to: .audio) { return .audio }
            if type.conforms(to: .image) { return .image }
            if type.conforms(to: .content) || type.conforms(to: .pdf) { return .document }
            return .other
        }
    }

    public struct LargeFile: Identifiable, Sendable, Hashable {
        public var id: String { item.id }
        public let item: FileItem
        public let kind: Kind
        public let lastOpened: Date?
        public let lastOpenedIsApproximate: Bool
    }

    public var roots: [URL]
    public var minimumSize: Int64
    public var olderThanDays: Int?

    public init(roots: [URL] = [PathUtils.home], minimumSize: Int64 = 100_000_000, olderThanDays: Int? = nil) {
        self.roots = roots; self.minimumSize = minimumSize; self.olderThanDays = olderThanDays
    }

    public func scan(progress: ProgressHandler? = nil) async -> [LargeFile] {
        await Task.detached(priority: .userInitiated) {
            var results = spotlightScan()
            if results.isEmpty {
                progress?(0.1, "Spotlight unavailable, scanning folders…")
                results = walkScan(progress: progress)
            }
            progress?(1, "Done")
            return results.sorted { $0.item.size > $1.item.size }
        }.value
    }

    private func passesFilters(_ url: URL) -> Bool {
        let path = url.path
        let library = PathUtils.library.path
        if path.hasPrefix(library + "/") { return false }
        if path.contains(".app/") || path.contains(".photoslibrary/") || path.contains(".fcpbundle/")
            || path.contains("/.Trash/") || path.contains(".musiclibrary/") || path.contains(".tvlibrary/") { return false }
        return !FileSizer.isDataless(url)
    }

    private func make(_ url: URL, lastUsed: Date?) -> LargeFile? {
        guard passesFilters(url), let item = FileItem.make(url), item.size >= minimumSize else { return nil }
        let lastOpened = lastUsed ?? item.accessed
        if let days = olderThanDays {
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            guard let lastOpened, lastOpened < cutoff else { return nil }
        }
        return LargeFile(item: item, kind: Kind.of(url), lastOpened: lastOpened, lastOpenedIsApproximate: lastUsed == nil)
    }

    /// Spotlight query (fast path).
    func spotlightScan() -> [LargeFile] {
        let queryString = "kMDItemFSSize > \(minimumSize) && kMDItemContentTypeTree != \"com.apple.package\"" as CFString
        guard let query = MDQueryCreate(kCFAllocatorDefault, queryString, nil, nil) else { return [] }
        MDQuerySetSearchScope(query, roots.map(\.path) as CFArray, 0)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        var results: [LargeFile] = []
        for index in 0..<MDQueryGetResultCount(query) {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { continue }
            let lastUsed = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
            if let file = make(URL(fileURLWithPath: path), lastUsed: lastUsed) { results.append(file) }
        }
        return results
    }

    /// File-system walk (fallback when Spotlight is disabled).
    func walkScan(progress: ProgressHandler?) -> [LargeFile] {
        var results: [LargeFile] = []
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        for root in roots {
            guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                         options: [.skipsPackageDescendants]) else { continue }
            for case let url as URL in e {
                if url.path == PathUtils.library.path { e.skipDescendants(); continue }
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true,
                      Int64(v.totalFileAllocatedSize ?? 0) >= minimumSize else { continue }
                if let file = make(url, lastUsed: AppInventory.lastUsedDate(url)) { results.append(file) }
            }
        }
        return results
    }
}

/// Smart Care check for clutter.
public struct ClutterHealthCheck: HealthCheck {
    public let id = "clutter"
    public let title = "Clutter"
    public init() {}

    public func run(progress: @escaping ProgressHandler) async -> CheckResult {
        let settings = SettingsStore.load()
        let files = await LargeFilesScanner(minimumSize: Int64(settings.largeFileMinimumMB) * 1_000_000,
                                            olderThanDays: settings.largeFileMinimumAgeDays).scan(progress: progress)
        let downloads = PathUtils.home.appendingPathComponent("Downloads")
        let dupes = await DuplicateFinder(roots: [downloads], minimumSize: 1_000_000).scan()
        let wasted = dupes.reduce(0) { $0 + $1.wastedBytes }
        var recs: [Recommendation] = []
        let bytes = files.reduce(Int64(0)) { $0 + $1.item.size }
        if !files.isEmpty {
            recs.append(Recommendation(id: "clutter.large", title: "\(Plural.count(files.count, "large file")) not opened in \(settings.largeFileMinimumAgeDays) days",
                                       detail: ByteFormat.string(bytes), module: .largeFiles, bytes: bytes))
        }
        if wasted > 0 {
            recs.append(Recommendation(id: "clutter.dupes", title: "Duplicates in Downloads",
                                       detail: "\(ByteFormat.string(wasted)) wasted", module: .duplicates, bytes: wasted))
        }
        return CheckResult(checkID: id, title: title,
                           headline: recs.isEmpty ? "No clutter found" : "\(ByteFormat.string(bytes + wasted)) to review",
                           recommendations: recs)
    }
}
