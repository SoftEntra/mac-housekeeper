import Foundation
import Darwin

/// A cloud storage provider with a local folder (docs/features/12-cloud-cleanup.md).
public struct CloudProvider: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable { case iCloud = "iCloud Drive", fileProvider = "File Provider" }
    public var id: String { root.path }
    public let name: String
    public let kind: Kind
    public let root: URL
    public var downloadedBytes: Int64 = 0
    public var totalItems: Int = 0
    public var downloadedItems: Int = 0
}

public struct CloudFile: Identifiable, Sendable, Hashable {
    public var id: String { url.path }
    public let url: URL
    public let provider: String
    public let localSize: Int64
    public let lastOpened: Date?
    public let isPinned: Bool
}

public enum CloudCleanup {
    public static func providers() -> [CloudProvider] {
        var result: [CloudProvider] = []
        let iCloud = PathUtils.library.appendingPathComponent("Mobile Documents")
        if FileManager.default.fileExists(atPath: iCloud.path) {
            result.append(CloudProvider(name: "iCloud Drive", kind: .iCloud, root: iCloud))
        }
        let cloudStorage = PathUtils.library.appendingPathComponent("CloudStorage")
        for entry in (try? FileManager.default.contentsOfDirectory(atPath: cloudStorage.path)) ?? [] where !entry.hasPrefix(".") {
            result.append(CloudProvider(name: providerName(entry), kind: .fileProvider,
                                        root: cloudStorage.appendingPathComponent(entry)))
        }
        return result
    }

    /// "GoogleDrive-me@example.com" → "Google Drive (me@example.com)"; unknown providers keep their folder name.
    static func providerName(_ folder: String) -> String {
        let known = [("Dropbox", "Dropbox"), ("GoogleDrive", "Google Drive"), ("OneDrive", "OneDrive"), ("Box", "Box"), ("iCloudDrive", "iCloud Drive")]
        guard let (prefix, name) = known.first(where: { folder.hasPrefix($0.0) }) else { return folder }
        var account = String(folder.dropFirst(prefix.count))
        if account.hasPrefix("-") { account.removeFirst() }
        if account.hasPrefix(prefix) { account = String(account.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces) }
        if account.hasPrefix("("), account.hasSuffix(")") { account = String(account.dropFirst().dropLast()) }
        return account.isEmpty ? name : "\(name) (\(account))"
    }

    /// Scans a provider for downloaded (locally stored) files.
    public static func scan(_ provider: CloudProvider, minimumSize: Int64 = 0,
                            progress: ProgressHandler? = nil) async -> (CloudProvider, [CloudFile]) {
        await Task.detached(priority: .userInitiated) {
            scanSync(provider, minimumSize: minimumSize, progress: progress)
        }.value
    }

    static func scanSync(_ provider: CloudProvider, minimumSize: Int64, progress: ProgressHandler?) -> (CloudProvider, [CloudFile]) {
            var updated = provider
            var files: [CloudFile] = []
            let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentAccessDateKey,
                                          .ubiquitousItemDownloadingStatusKey]
            guard let e = FileManager.default.enumerator(at: provider.root, includingPropertiesForKeys: keys,
                                                         options: [.skipsPackageDescendants]) else { return (updated, []) }
            var count = 0
            for case let url as URL in e {
                if Task.isCancelled { break }
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
                updated.totalItems += 1
                var st = stat()
                let dataless = lstat(url.path, &st) == 0 && (st.st_flags & UInt32(SF_DATALESS)) != 0
                let notDownloaded = v.ubiquitousItemDownloadingStatus == .notDownloaded
                guard !dataless, !notDownloaded else { continue }
                let size = Int64(v.totalFileAllocatedSize ?? 0)
                guard size > 0 else { continue }
                updated.downloadedItems += 1
                updated.downloadedBytes += size
                if size >= minimumSize {
                    files.append(CloudFile(url: url, provider: provider.name, localSize: size,
                                           lastOpened: AppInventory.lastUsedDate(url) ?? v.contentAccessDate,
                                           isPinned: isPinned(url)))
                }
                count += 1
                if count % 500 == 0 { progress?(0.5, url.lastPathComponent) }
            }
            return (updated, files.sorted { $0.localSize > $1.localSize })
    }

    /// Detects "Always keep on this device" (File Provider pinning xattr).
    static func isPinned(_ url: URL) -> Bool {
        let names = ["com.apple.fileprovider.pinned", "com.apple.fileprovider.pinned#PX"]
        return names.contains { getxattr(url.path, $0, nil, 0, 0, XATTR_NOFOLLOW) >= 0 }
    }

    /// Removes local copies; files stay in the cloud. Pinned files are skipped.
    public static func evict(_ files: [CloudFile]) async -> CleanupReport {
        let session = await Journal.shared.newSession(label: "cloud-evict")
        var report = CleanupReport(session: session)
        for file in files {
            if file.isPinned {
                report.failures.append(CleanupFailure(path: file.url.path, reason: "Pinned to this Mac"))
                continue
            }
            var ok = false
            if file.url.path.hasPrefix(PathUtils.library.appendingPathComponent("Mobile Documents").path) {
                ok = (try? FileManager.default.evictUbiquitousItem(at: file.url)) != nil
                if !ok { ok = (try? await Shell.run("brctl", ["evict", file.url.path]))?.succeeded ?? false }
            } else {
                ok = (try? await Shell.run("fileproviderctl", ["evict", file.url.path]))?.succeeded ?? false
            }
            if ok {
                report.freedBytes += file.localSize
                report.removedCount += 1
                await Journal.shared.record(.init(date: Date(), session: session, kind: .evicted, ruleID: "cloud",
                                                  originalPath: file.url.path, newPath: nil, size: file.localSize))
            } else {
                report.failures.append(CleanupFailure(path: file.url.path,
                                                      reason: "\(file.provider) refused. Use its “Remove Download / Free up space” option."))
            }
        }
        HistoryStore.append(HistoryEvent(module: .cloud, summary: "Removed local copies of \(report.removedCount) cloud files",
                                         freedBytes: report.freedBytes, itemCount: report.removedCount, session: session))
        return report
    }
}
