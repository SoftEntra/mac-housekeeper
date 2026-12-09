import Foundation
import Darwin

/// Fast allocated-size measurement using `fts(3)`. Counts hard links once and never
/// follows symlinks or crosses into other volumes.
public enum FileSizer {
    private struct Inode: Hashable { let dev: Int32; let ino: UInt64 }

    /// Allocated bytes of a file or a whole directory tree.
    public static func allocatedSize(of url: URL, crossMounts: Bool = false) -> Int64 {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) != S_IFDIR {
            return Int64(st.st_blocks) * 512
        }
        return treeSize(url.path, crossMounts: crossMounts)
    }

    private static func treeSize(_ path: String, crossMounts: Bool) -> Int64 {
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
