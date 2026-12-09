import Foundation
import Darwin

/// Fast allocated-size measurement using `fts(3)`. Counts hard links once and never
/// follows symlinks or crosses into other volumes.
public enum FileSizer {
    private struct Inode: Hashable { let dev: Int32; let ino: UInt64 }

    /// Allocated bytes of a file or a whole directory tree. Large trees are measured with one
    /// concurrent fts walk per first-level child (hard links are de-duplicated within each child).
    public static func allocatedSize(of url: URL, crossMounts: Bool = false, parallel: Bool = true) -> Int64 {
        allocatedSize(of: url, crossMounts: crossMounts, fanOut: parallel ? 1 : 0)
    }

    /// `fanOut` = number of directory levels measured concurrently before switching to a single fts walk.
    /// Hard links are de-duplicated within each walk (a link pair split across sub-folders may count twice).
    static func allocatedSize(of url: URL, crossMounts: Bool, fanOut: Int) -> Int64 {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) != S_IFDIR {
            return Int64(st.st_blocks) * 512
        }
        guard fanOut > 0, let children = try? FileManager.default.contentsOfDirectory(atPath: url.path), children.count > 1 else {
            return treeSize(url.path, crossMounts: crossMounts)
        }
        let rootDev = st.st_dev
        // Files directly inside: sequential, with hard links counted once.
        var total = Int64(st.st_blocks) * 512
        var seen = Set<Inode>()
        var dirs: [String] = []
        for child in children {
            let path = (url.path as NSString).appendingPathComponent(child)
            var cst = stat()
            guard lstat(path, &cst) == 0, crossMounts || cst.st_dev == rootDev else { continue }
            if (cst.st_mode & S_IFMT) == S_IFDIR {
                dirs.append(path)
            } else {
                if cst.st_nlink > 1 && !seen.insert(Inode(dev: cst.st_dev, ino: cst.st_ino)).inserted { continue }
                total += Int64(cst.st_blocks) * 512
            }
        }
        // Sub-folders: one concurrent fts walk each.
        let sizes = UnsafeMutableBufferPointer<Int64>.allocate(capacity: dirs.count)
        sizes.initialize(repeating: 0)
        defer { sizes.deallocate() }
        nonisolated(unsafe) let out = sizes.baseAddress
        let frozen = dirs
        DispatchQueue.concurrentPerform(iterations: frozen.count) { i in
            let dir = frozen[i]
            var dst = stat()
            let dataless = lstat(dir, &dst) == 0 && (dst.st_flags & UInt32(SF_DATALESS)) != 0
            out?[i] = dataless ? Int64(dst.st_blocks) * 512
                : allocatedSize(of: URL(fileURLWithPath: dir), crossMounts: crossMounts, fanOut: fanOut - 1)
        }
        return total + sizes.reduce(0, +)
    }

    private static func treeSize(_ path: String, crossMounts: Bool) -> Int64 {
        var st = stat()
        guard lstat(path, &st) == 0 else { return 0 }
        let bulk = BulkWalker.totals(path, rootDevice: st.st_dev, crossMounts: crossMounts)
        if bulk.files > 0 || bulk.bytes > 0 { return Int64(st.st_blocks) * 512 + bulk.bytes }
        return ftsTreeSize(path, crossMounts: crossMounts)
    }

    /// Fallback walker for file systems without getattrlistbulk support.
    private static func ftsTreeSize(_ path: String, crossMounts: Bool) -> Int64 {
        var total: Int64 = 0
        var seen = Set<Inode>()
        var options = FTS_PHYSICAL | FTS_NOCHDIR
        if !crossMounts { options |= FTS_XDEV }

        path.withCString { cPath in
            var paths: [UnsafeMutablePointer<CChar>?] = [strdup(cPath), nil]
            defer { free(paths[0]) }
            guard let fts = fts_open(&paths, options, nil) else { return }
            defer { fts_close(fts) }
            while let entry = fts_read(fts) {
                let info = Int32(entry.pointee.fts_info)
                switch info {
                case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                    guard let st = entry.pointee.fts_statp?.pointee else { continue }
                    if st.st_nlink > 1 {
                        let key = Inode(dev: st.st_dev, ino: st.st_ino)
                        if !seen.insert(key).inserted { continue }
                    }
                    total += Int64(st.st_blocks) * 512
                case FTS_D:
                    // Do not descend into dataless (cloud placeholder) directories.
                    if let st = entry.pointee.fts_statp?.pointee, (st.st_flags & UInt32(SF_DATALESS)) != 0 {
                        fts_set(fts, entry, FTS_SKIP)
                    }
                case FTS_DP:
                    if let st = entry.pointee.fts_statp?.pointee { total += Int64(st.st_blocks) * 512 }
                default:
                    continue
                }
            }
        }
        return total
    }

    /// True when the item is a cloud placeholder that uses no local space.
    public static func isDataless(_ url: URL) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return false }
        return (st.st_flags & UInt32(SF_DATALESS)) != 0
    }
}
