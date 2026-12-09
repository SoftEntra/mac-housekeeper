import Foundation

/// One recorded cleanup action, used for Undo.
public struct JournalEntry: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case trashed, deleted, command, evicted, quarantined, disabled }
    public let date: Date
    public let session: String
    public let kind: Kind
    public let ruleID: String?
    public let originalPath: String
    /// Location after the action (Trash or quarantine path) — present when restorable.
    public let newPath: String?
    public let size: Int64
}

/// Append-only JSON-lines log of every action, grouped into sessions.
public actor Journal {
    public static let shared = Journal()
    private let directory: URL
    private let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()

    /// Session ids start with this timestamp and are sorted as strings, so the format must not depend on
    /// the user's locale or calendar (which can produce non-ASCII digits or a different year).
    private let sessionFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()
    /// Handle of the session file being written, kept open while a cleanup records many items.
    private var openHandle: (session: String, handle: FileHandle)?

    public init(directory: URL = AppPaths.journalDirectory) {
        self.directory = directory
    }

    public func newSession(label: String) -> String {
        closeHandle()
        return "\(sessionFormatter.string(from: Date()))-\(label)-\(UUID().uuidString.prefix(6))"
    }

    public func record(_ entry: JournalEntry) {
        guard var data = try? encoder.encode(entry) else { return }
        data.append(0x0A)
        if openHandle?.session != entry.session {
            closeHandle()
            let file = directory.appendingPathComponent("\(entry.session).jsonl")
            if !FileManager.default.fileExists(atPath: file.path) {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: file.path, contents: nil)
            }
            guard let handle = try? FileHandle(forWritingTo: file) else { return }
            _ = try? handle.seekToEnd()
            openHandle = (entry.session, handle)
        }
        try? openHandle?.handle.write(contentsOf: data)
    }

    private func closeHandle() {
        try? openHandle?.handle.close()
        openHandle = nil
    }

    /// Sessions, newest first.
    public func sessions() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "jsonl" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted(by: >)
    }

    public func entries(session: String) -> [JournalEntry] {
        if openHandle?.session == session { closeHandle() }
        let file = directory.appendingPathComponent("\(session).jsonl")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { try? decoder.decode(JournalEntry.self, from: Data($0.utf8)) }
    }

    /// Restores every restorable item of a session. Returns the number of restored items.
    @discardableResult
    public func undo(session: String) -> (restored: Int, failed: [String]) {
        var restored = 0
        var failed: [String] = []
        let fm = FileManager.default
        for entry in entries(session: session).reversed() {
            guard [.trashed, .quarantined].contains(entry.kind), let from = entry.newPath else { continue }
            let original = URL(fileURLWithPath: entry.originalPath)
            do {
                try fm.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: original.path) { failed.append(entry.originalPath); continue }
                try fm.moveItem(at: URL(fileURLWithPath: from), to: original)
                restored += 1
            } catch {
                failed.append(entry.originalPath)
            }
        }
        if failed.isEmpty {
            if openHandle?.session == session { closeHandle() }
            try? fm.removeItem(at: directory.appendingPathComponent("\(session).jsonl"))
            if restored > 0 { HistoryStore.markUndone(session: session) }
        }
        return (restored, failed)
    }

    /// Latest session that has restorable entries.
    public func lastUndoableSession() -> String? {
        sessions().first { entries(session: $0).contains { [.trashed, .quarantined].contains($0.kind) && $0.newPath != nil } }
    }
}
