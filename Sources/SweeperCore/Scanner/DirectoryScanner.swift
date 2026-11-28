import Foundation

public struct ScanOptions: Sendable {
    /// Descend into other mounted volumes.
    public var crossVolumes = false
    /// Per directory, keep this many of the largest files and fold the rest into one aggregate node.
    public var maxFilesPerDirectory = 200
    /// Depth down to which subdirectories are scanned in parallel.
    public var parallelDepth = 2

    public init() {}
}

/// Walks a directory tree and builds a `FileNode` tree of allocated sizes.
public struct DirectoryScanner: Sendable {
    public var options: ScanOptions

    public init(options: ScanOptions = ScanOptions()) {
        self.options = options
    }

    public func scan(_ root: URL, progress: ScanProgress? = nil) async throws -> FileNode {
        let path = root.standardizedFileURL.path
        guard let entry = FSWalk.stat(path) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: path])
        }
        let context = Context(rootDevice: entry.device, links: HardLinkTracker(), progress: progress)
        guard entry.kind == .directory else {
            return FileNode(name: entry.name, path: path, size: entry.allocated, kind: .file)
        }
        let name = path == "/" ? "/" : entry.name
        return try await scanDirectory(name: name, path: path, ownSize: entry.allocated, depth: 0, context: context)
    }

    /// Total allocated size of a path, counting hard links once.
    public func totalSize(of url: URL) async -> Int64 {
        (try? await scan(url).size) ?? 0
    }

    // MARK: - Internals

    private struct Context: Sendable {
        let rootDevice: Int32
        let links: HardLinkTracker
        let progress: ScanProgress?
    }

    private func scanDirectory(name: String, path: String, ownSize: Int64, depth: Int,
                               context: Context) async throws -> FileNode {
        guard depth < options.parallelDepth else {
            return try scanDirectorySync(name: name, path: path, ownSize: ownSize, context: context)
        }
        try Task.checkCancellation()
        guard let entries = FSWalk.list(path) else {
            return .directory(name: name, path: path, children: [], ownSize: ownSize, isIncomplete: true)
        }
        var (files, subdirs) = partition(entries, parent: path, context: context)
        let children = try await withThrowingTaskGroup(of: FileNode.self) { group in
            for dir in subdirs {
                let childPath = FSWalk.join(path, dir.name)
                group.addTask {
                    try await scanDirectory(name: dir.name, path: childPath, ownSize: dir.allocated,
                                            depth: depth + 1, context: context)
                }
            }
            var result: [FileNode] = []
            result.reserveCapacity(subdirs.count)
            for try await node in group { result.append(node) }
            return result
        }
        files = collapse(files, in: path)
        return .directory(name: name, path: path, children: children + files, ownSize: ownSize)
    }

    private func scanDirectorySync(name: String, path: String, ownSize: Int64,
                                   context: Context) throws -> FileNode {
        if Task.isCancelled { throw CancellationError() }
        guard let entries = FSWalk.list(path) else {
            return .directory(name: name, path: path, children: [], ownSize: ownSize, isIncomplete: true)
        }
        let (files, subdirs) = partition(entries, parent: path, context: context)
        var children: [FileNode] = []
        children.reserveCapacity(subdirs.count + min(files.count, options.maxFilesPerDirectory + 1))
        for dir in subdirs {
            children.append(try scanDirectorySync(name: dir.name, path: FSWalk.join(path, dir.name),
                                                  ownSize: dir.allocated, context: context))
        }
        children += collapse(files, in: path)
        return .directory(name: name, path: path, children: children, ownSize: ownSize)
    }

    /// Splits entries into file nodes and subdirectories worth descending into.
    private func partition(_ entries: [RawEntry], parent: String,
                           context: Context) -> ([FileNode], [RawEntry]) {
        var files: [FileNode] = []
        var subdirs: [RawEntry] = []
        var bytes: Int64 = 0
        for entry in entries {
            switch entry.kind {
            case .directory:
                if options.crossVolumes || entry.device == context.rootDevice {
                    subdirs.append(entry)
                }
            case .file, .other, .symlink:
                guard context.links.firstSighting(entry) else { continue }
                files.append(FileNode(name: entry.name, path: FSWalk.join(parent, entry.name),
                                      size: entry.allocated, kind: .file))
                bytes += entry.allocated
            }
        }
        context.progress?.add(files: files.count, bytes: bytes, at: parent)
        return (files, subdirs)
    }

    /// Keeps the largest files and folds the remainder into a single aggregate node.
    private func collapse(_ files: [FileNode], in parent: String) -> [FileNode] {
        let limit = options.maxFilesPerDirectory
        guard files.count > limit else { return files }
        let sorted = files.sorted { $0.size > $1.size }
        let rest = sorted[limit...]
        let aggregate = FileNode(
            name: "\(rest.count) smaller files",
            path: FSWalk.join(parent, "\u{1}smaller-files"),
            size: rest.reduce(0) { $0 + $1.size },
            kind: .aggregate(count: rest.count),
            fileCount: rest.count
        )
        return Array(sorted[..<limit]) + [aggregate]
    }
}
