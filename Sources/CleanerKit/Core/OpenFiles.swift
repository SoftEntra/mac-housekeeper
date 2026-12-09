import Foundation
import Darwin
import CleanerHelperProtocol

/// Open-file guard (docs/features/README.md §S1.6): finds a process that holds a file open.
public enum OpenFiles {
    /// Name of a process that has `url` open, or nil. Takes a fresh snapshot each call;
    /// when checking many files, take one `Snapshot` and query it instead.
    public static func holder(of url: URL) -> String? {
        Snapshot().holder(of: url)
    }

    /// Every file currently open by the user's processes, captured once.
    /// One snapshot costs a single pass over the process table (milliseconds), whereas
    /// `proc_listpidspath` walks every process for every path queried.
    public struct Snapshot: Sendable {
        private let openPaths: [String: Int32]

        public init() {
            var paths: [String: Int32] = [:]
            let me = getpid()
            for pid in Self.allPIDs() where pid > 0 && pid != me {
                for path in Self.openFiles(of: pid) where paths[path] == nil {
                    paths[path] = pid
                }
            }
            openPaths = paths
        }

        /// Name of a process that has `url` open, or nil.
        public func holder(of url: URL) -> String? {
            guard let pid = openPaths[HelperPathPolicy.canonical(url.path)] else { return nil }
            return SystemMonitor.processName(pid)
        }

        private static func allPIDs() -> [Int32] {
            let estimate = proc_listallpids(nil, 0)
            guard estimate > 0 else { return [] }
            var pids = [Int32](repeating: 0, count: Int(estimate) + 64)
            let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
            return count > 0 ? Array(pids.prefix(Int(count))) : []
        }

        private static func openFiles(of pid: Int32) -> [String] {
            let bufferSize = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard bufferSize > 0 else { return [] }
            let stride = MemoryLayout<proc_fdinfo>.stride
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(bufferSize) / stride)
            let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, bufferSize)
            guard used > 0 else { return [] }
            var result: [String] = []
            for fd in fds.prefix(Int(used) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var info = vnode_fdinfowithpath()
                let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
                let path = withUnsafePointer(to: info.pvip.vip_path) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
                }
                if !path.isEmpty { result.append(HelperPathPolicy.canonical(path)) }
            }
            return result
        }
    }
}
