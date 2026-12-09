import Foundation
import SQLite3

/// Tiny SQLite wrapper (system libsqlite3) for browser and TCC databases.
public final class SQLiteDB {
    private var handle: OpaquePointer?

    public enum Error: Swift.Error, LocalizedError {
        case open(String), query(String)
        public var errorDescription: String? {
            switch self { case let .open(m): "Could not open database: \(m)"; case let .query(m): "Database error: \(m)" }
        }
    }

    public init(_ url: URL, readOnly: Bool, create: Bool = false) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | (create ? SQLITE_OPEN_CREATE : 0))
        // immutable=1 avoids taking locks on read-only access to live databases.
        let path = readOnly ? "file:\(url.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.path)?immutable=1" : url.path
        guard sqlite3_open_v2(path, &handle, flags | (readOnly ? SQLITE_OPEN_URI : 0), nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw Error.open(message)
        }
        sqlite3_busy_timeout(handle, 2000)
    }

    deinit { sqlite3_close(handle) }

    public func execute(_ sql: String) throws {
        var error: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(handle, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(error)
            throw Error.query(message)
        }
    }

    /// Runs a query and returns rows as column-name → value (String/Int64/Double/nil).
    public func query(_ sql: String) throws -> [[String: Any?]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw Error.query(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(stmt) }
        var rows: [[String: Any?]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: Any?] = [:]
            for i in 0..<sqlite3_column_count(stmt) {
                let name = String(cString: sqlite3_column_name(stmt, i))
                switch sqlite3_column_type(stmt, i) {
                case SQLITE_INTEGER: row[name] = sqlite3_column_int64(stmt, i)
                case SQLITE_FLOAT: row[name] = sqlite3_column_double(stmt, i)
                case SQLITE_TEXT: row[name] = String(cString: sqlite3_column_text(stmt, i))
                default: row[name] = nil
                }
            }
            rows.append(row)
        }
        return rows
    }

    public func scalarInt(_ sql: String) -> Int {
        guard let row = try? query(sql).first, let value = row.values.first else { return 0 }
        return Int((value as? Int64) ?? 0)
    }

    public func tableExists(_ name: String) -> Bool {
        scalarInt("SELECT count(*) FROM sqlite_master WHERE type='table' AND name='\(name)'") > 0
    }

    public func columns(of table: String) -> Set<String> {
        Set(((try? query("PRAGMA table_info(\(table))")) ?? []).compactMap { $0["name"] as? String })
    }
}
