import Darwin
import os
import Foundation

/// One directory entry as returned by `lstat`, without following symlinks.
struct RawEntry: Sendable {
    enum Kind: Sendable { case file, directory, symlink, other }

    let name: String
    let kind: Kind
    /// Allocated bytes on disk (`st_blocks * 512`), which is what actually frees up when removed.
    let allocated: Int64
    let device: Int32
    let inode: UInt64
    let linkCount: UInt16
    /// The later of access and modification time.
    let lastUsed: TimeInterval
}

enum FSWalk {
    /// Lists a directory with one `fstatat` per entry. Returns nil when the directory can't be opened.
    static func list(_ path: String) -> [RawEntry]? {
        guard let dir = opendir(path) else { return nil }
        defer { closedir(dir) }
        let fd = dirfd(dir)
        var entries: [RawEntry] = []
        while let ent = readdir(dir) {
            let name = withUnsafeBytes(of: ent.pointee.d_name) { raw in
                String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            if name == "." || name == ".." { continue }
            var st = Darwin.stat()
            guard fstatat(fd, name, &st, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            entries.append(RawEntry(name: name, stat: st))
        }
        return entries
    }

    static func stat(_ path: String) -> RawEntry? {
        var st = Darwin.stat()
        guard lstat(path, &st) == 0 else { return nil }
        return RawEntry(name: (path as NSString).lastPathComponent, stat: st)
    }

    static func join(_ parent: String, _ name: String) -> String {
        parent.hasSuffix("/") ? parent + name : parent + "/" + name
    }
}

extension RawEntry {
    init(name: String, stat st: Darwin.stat) {
        let kind: Kind
        switch st.st_mode & S_IFMT {
        case S_IFDIR: kind = .directory
        case S_IFREG: kind = .file
        case S_IFLNK: kind = .symlink
        default: kind = .other
        }
        self.init(
            name: name,
            kind: kind,
            allocated: Int64(st.st_blocks) * 512,
            device: st.st_dev,
            inode: st.st_ino,
            linkCount: st.st_nlink,
            lastUsed: TimeInterval(max(st.st_atimespec.tv_sec, st.st_mtimespec.tv_sec))
        )
    }
}

/// Tracks inodes of multiply-linked files so each is counted once.
final class HardLinkTracker: Sendable {
    private struct Key: Hashable { let device: Int32; let inode: UInt64 }
    private let seen = OSAllocatedUnfairLock(initialState: Set<Key>())

    /// Returns true the first time a given inode is seen.
    func firstSighting(_ entry: RawEntry) -> Bool {
        guard entry.linkCount > 1 else { return true }
        let key = Key(device: entry.device, inode: entry.inode)
        return seen.withLock { $0.insert(key).inserted }
    }
}
