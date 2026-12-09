import Foundation
import Darwin

/// Open-file guard (docs/features/README.md §S1.6): finds a process that holds a file open.
public enum OpenFiles {
    /// Name of a process that has `url` open, or nil.
    public static func holder(of url: URL) -> String? {
        let path = url.path
        let size = proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, path, 0, nil, 0)
        guard size > 0 else { return nil }
        var pids = [Int32](repeating: 0, count: Int(size) / MemoryLayout<Int32>.size + 1)
        let bytes = proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, path, 0, &pids, Int32(pids.count * MemoryLayout<Int32>.size))
        let count = Int(bytes) / MemoryLayout<Int32>.size
        guard let pid = pids.prefix(count).first(where: { $0 > 0 && $0 != getpid() }) else { return nil }
        return SystemMonitor.processName(pid)
    }
}
