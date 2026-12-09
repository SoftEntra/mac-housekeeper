import Foundation
import Darwin

/// Directory walker built on `getattrlistbulk(2)`: one system call returns name, type, flags, device,
/// file id, link count and allocated size for many entries at once — several times faster than
/// `stat`-per-file walkers such as `fts`/`du` on APFS.
enum BulkWalker {
    struct Totals {
        var bytes: Int64 = 0
        var files: Int = 0
    }

    struct Entry {
        let name: String
        let isDirectory: Bool
        let isSymlink: Bool
        let flags: UInt32
        let device: Int32
        let fileID: UInt64
        let linkCount: UInt32
        let allocatedSize: Int64
    }

    private static let bufferSize = 256 * 1024

    /// Calls `body` for every entry of the directory open at `fd`. Returns false when it can't be read.
    @discardableResult
    static func forEachEntry(fd: Int32, _ body: (Entry) -> Void) -> Bool {
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 8)
        defer { buffer.deallocate() }
        return forEachEntry(fd: fd, buffer: buffer, body)
    }

    /// Same as `forEachEntry(fd:_:)`, reading into a caller-owned buffer of `bufferSize` bytes so a
    /// recursive walk allocates it once instead of once per directory.
    @discardableResult
    static func forEachEntry(fd: Int32, buffer: UnsafeMutableRawPointer, _ body: (Entry) -> Void) -> Bool {
        var attrList = attrlist()
        attrList.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        attrList.commonattr = attrgroup_t(UInt32(bitPattern: Int32(truncatingIfNeeded: ATTR_CMN_RETURNED_ATTRS))) | attrgroup_t(ATTR_CMN_NAME) | attrgroup_t(ATTR_CMN_DEVID)
            | attrgroup_t(ATTR_CMN_OBJTYPE) | attrgroup_t(ATTR_CMN_FLAGS) | attrgroup_t(ATTR_CMN_FILEID)
        attrList.fileattr = attrgroup_t(ATTR_FILE_LINKCOUNT) | attrgroup_t(ATTR_FILE_ALLOCSIZE)

        while true {
            let count = getattrlistbulk(fd, &attrList, buffer, bufferSize, 0)
            if count < 0 { return false }
            if count == 0 { return true }
            var entryStart = buffer
            for _ in 0..<count {
                let length = Int(entryStart.load(as: UInt32.self))
                var p = entryStart + 4
                let returned = p.loadUnaligned(as: attribute_set_t.self)
                p += MemoryLayout<attribute_set_t>.size

                var name = ""
                if returned.commonattr & attrgroup_t(ATTR_CMN_NAME) != 0 {
                    let ref = p.loadUnaligned(as: attrreference_t.self)
                    let namePtr = (p + Int(ref.attr_dataoffset)).assumingMemoryBound(to: CChar.self)
                    name = String(cString: namePtr)
                    p += MemoryLayout<attrreference_t>.size
                }
                var device: Int32 = 0
                if returned.commonattr & attrgroup_t(ATTR_CMN_DEVID) != 0 {
                    device = p.loadUnaligned(as: Int32.self); p += 4
                }
                var type: UInt32 = 0
                if returned.commonattr & attrgroup_t(ATTR_CMN_OBJTYPE) != 0 {
                    type = p.loadUnaligned(as: UInt32.self); p += 4
                }
                var flags: UInt32 = 0
                if returned.commonattr & attrgroup_t(ATTR_CMN_FLAGS) != 0 {
                    flags = p.loadUnaligned(as: UInt32.self); p += 4
                }
                var fileID: UInt64 = 0
                if returned.commonattr & attrgroup_t(ATTR_CMN_FILEID) != 0 {
                    fileID = p.loadUnaligned(as: UInt64.self); p += 8
                }
                var linkCount: UInt32 = 1
                if returned.fileattr & attrgroup_t(ATTR_FILE_LINKCOUNT) != 0 {
                    linkCount = p.loadUnaligned(as: UInt32.self); p += 4
                }
                var alloc: Int64 = 0
                if returned.fileattr & attrgroup_t(ATTR_FILE_ALLOCSIZE) != 0 {
                    alloc = p.loadUnaligned(as: Int64.self); p += 8
                }
                body(Entry(name: name, isDirectory: type == UInt32(VDIR.rawValue), isSymlink: type == UInt32(VLNK.rawValue),
                           flags: flags, device: device, fileID: fileID, linkCount: linkCount, allocatedSize: alloc))
                entryStart += length
            }
        }
    }

    /// Total allocated size of the tree under `path` (directories themselves are not counted).
    /// Returns nil when the top folder cannot be read with `getattrlistbulk` (callers then fall back to fts).
    static func totals(_ path: String, rootDevice: Int32?, crossMounts: Bool) -> Totals? {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 8)
        defer { buffer.deallocate() }
        var totals = Totals()
        var seen = Set<UInt64>()
        guard walk(fd: fd, buffer: buffer, rootDevice: rootDevice, crossMounts: crossMounts, totals: &totals, seen: &seen) else {
            return nil
        }
        return totals
    }

    @discardableResult
    private static func walk(fd: Int32, buffer: UnsafeMutableRawPointer, rootDevice: Int32?, crossMounts: Bool,
                             totals: inout Totals, seen: inout Set<UInt64>) -> Bool {
        var subdirs: [String] = []
        let readable = forEachEntry(fd: fd, buffer: buffer) { e in
            if e.isDirectory {
                if (e.flags & UInt32(SF_DATALESS)) != 0 { return }
                if !crossMounts, let rootDevice, e.device != rootDevice { return }
                subdirs.append(e.name)
            } else {
                if (e.flags & UInt32(SF_DATALESS)) != 0 { totals.files += 1; return }
                if e.linkCount > 1 && !seen.insert(e.fileID).inserted { return }
                totals.bytes += e.allocatedSize
                totals.files += 1
            }
        }
        for name in subdirs {
            let child = openat(fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard child >= 0 else { continue }
            walk(fd: child, buffer: buffer, rootDevice: rootDevice, crossMounts: crossMounts, totals: &totals, seen: &seen)
            close(child)
        }
        return readable
    }
}
