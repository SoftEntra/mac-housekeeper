import Foundation

/// Watches a directory for added and removed entries (non-recursive, kqueue-based).
public final class DirectoryWatcher: @unchecked Sendable {
    public typealias Handler = @Sendable (_ added: [URL], _ removed: [URL]) -> Void

    private let url: URL
    private let handler: Handler
    private let queue = DispatchQueue(label: "app.cleaner.DirectoryWatcher", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var known: Set<String> = []
    private var pending: DispatchWorkItem?

    public init(url: URL, handler: @escaping Handler) {
        self.url = url
        self.handler = handler
    }

    public func start() {
        queue.async { [self] in
            known = snapshot()
            let fd = open(url.path, O_EVTONLY)
            guard fd >= 0 else { return }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: queue)
            source.setEventHandler { [weak self] in self?.scheduleDiff() }
            source.setCancelHandler { close(fd) }
            source.resume()
            self.source = source
        }
    }

    public func stop() {
        queue.async { [self] in source?.cancel(); source = nil }
    }

    /// Coalesces bursts of events (downloads write many times) into one diff.
    private func scheduleDiff() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.diff() }
        pending = work
        queue.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func diff() {
        let current = snapshot()
        let added = current.subtracting(known).map { url.appendingPathComponent($0) }
        let removed = known.subtracting(current).map { url.appendingPathComponent($0) }
        known = current
        if !added.isEmpty || !removed.isEmpty { handler(added, removed) }
    }

    private func snapshot() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        // Ignore partial downloads.
        return Set(names.filter { !$0.hasPrefix(".") && !$0.hasSuffix(".download") && !$0.hasSuffix(".crdownload") && !$0.hasSuffix(".part") })
    }
}
