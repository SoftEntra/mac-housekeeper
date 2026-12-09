import Foundation

/// One completed run of any module, shown in the History view.
public struct HistoryEvent: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    public var date: Date
    public var module: Module
    public var summary: String
    public var freedBytes: Int64
    public var itemCount: Int
    public var session: String?

    public init(module: Module, summary: String, freedBytes: Int64 = 0, itemCount: Int = 0, session: String? = nil) {
        id = UUID(); date = Date(); self.module = module; self.summary = summary
        self.freedBytes = freedBytes; self.itemCount = itemCount; self.session = session
    }
}

/// Local-only activity history (never leaves the machine).
public enum HistoryStore {
    private static let lock = NSLock()
    private static let maxEvents = 1000

    public static func load() -> [HistoryEvent] {
        lock.lock(); defer { lock.unlock() }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: AppPaths.historyFile),
              let events = try? decoder.decode([HistoryEvent].self, from: data) else { return [] }
        return events
    }

    public static func append(_ event: HistoryEvent) {
        var events = load()
        lock.lock(); defer { lock.unlock() }
        events.insert(event, at: 0)
        if events.count > maxEvents { events.removeLast(events.count - maxEvents) }
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(events) { try? data.write(to: AppPaths.historyFile, options: .atomic) }
    }

    public static func totalFreed() -> Int64 { load().reduce(0) { $0 + $1.freedBytes } }

    public static func clear() {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: AppPaths.historyFile)
    }
}
