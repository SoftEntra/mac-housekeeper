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
    /// Set when the cleanup was undone; its space no longer counts as freed.
    public var undone: Bool?

    public var isUndone: Bool { undone == true }
    public var effectiveFreedBytes: Int64 { isUndone ? 0 : freedBytes }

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
        return loadLocked()
    }

    private static func loadLocked() -> [HistoryEvent] {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: AppPaths.historyFile),
              let events = try? decoder.decode([HistoryEvent].self, from: data) else { return [] }
        return events
    }

    public static func append(_ event: HistoryEvent) {
        lock.lock(); defer { lock.unlock() }
        var events = loadLocked()
        events.insert(event, at: 0)
        if events.count > maxEvents { events.removeLast(events.count - maxEvents) }
        save(events)
    }

    /// Marks every event of a cleanup session as undone.
    public static func markUndone(session: String) {
        lock.lock(); defer { lock.unlock() }
        var events = loadLocked()
        var changed = false
        for index in events.indices where events[index].session == session && !events[index].isUndone {
            events[index].undone = true
            changed = true
        }
        if changed { save(events) }
    }

    /// Caller holds `lock`, so a load-change-save sequence cannot interleave with another one.
    private static func save(_ events: [HistoryEvent]) {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(events) { try? data.write(to: AppPaths.historyFile, options: .atomic) }
    }

    public static func totalFreed() -> Int64 { load().reduce(0) { $0 + $1.effectiveFreedBytes } }

    public static func clear() {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: AppPaths.historyFile)
    }
}
