import Foundation

public struct LargeFile: Identifiable, Sendable, Hashable {
    public let path: String
    public let size: Int64
    public let lastUsed: Date

    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }
    public var folder: String { (path as NSString).deletingLastPathComponent }
}

/// Finds files above a size threshold, optionally only ones not used since a cutoff date.
public struct LargeFileFinder: Sendable {
    public var minimumSize: Int64
    public var unusedSince: Date?
    public var limit: Int
    public var policy: SafetyPolicy

    public init(minimumSize: Int64 = 500_000_000, unusedSince: Date? = nil, limit: Int = 2000,
                policy: SafetyPolicy = SafetyPolicy()) {
        self.minimumSize = minimumSize
        self.unusedSince = unusedSince
        self.limit = limit
        self.policy = policy
    }

    /// `onBatch` receives matches as each subtree finishes, for streaming results into the UI.
    public func find(in root: URL, progress: ScanProgress? = nil,
                     onBatch: (@Sendable ([LargeFile]) async -> Void)? = nil) async throws -> [LargeFile] {
        let rootPath = root.standardizedFileURL.path
        guard let rootEntry = FSWalk.stat(rootPath), rootEntry.kind == .directory else { return [] }
        let finder = self
        let device = rootEntry.device

        // Walk the first two levels here, then hand each subtree to its own task.
        var matches: [LargeFile] = []
        var frontier = [rootPath]
        for _ in 0..<2 {
            var next: [String] = []
            for dir in frontier {
                let (found, subdirs) = finder.visit(dir, device: device, progress: progress)
                matches += found
                next += subdirs
            }
            frontier = next
        }
        if !matches.isEmpty { await onBatch?(matches) }

        let subtrees = frontier
        let width = max(2, ProcessInfo.processInfo.activeProcessorCount)
        try await withThrowingTaskGroup(of: [LargeFile].self) { group in
            var iterator = subtrees.makeIterator()
            func addNext() -> Bool {
                guard let dir = iterator.next() else { return false }
                group.addTask { try finder.walk(dir, device: device, progress: progress) }
                return true
            }
            for _ in 0..<width where addNext() {}
            while let found = try await group.next() {
                matches += found
                if !found.isEmpty { await onBatch?(found) }
                _ = addNext()
            }
        }
        matches.sort { $0.size > $1.size }
        return Array(matches.prefix(limit))
    }

    private func walk(_ root: String, device: Int32, progress: ScanProgress?) throws -> [LargeFile] {
        var matches: [LargeFile] = []
        var stack = [root]
        var visited = 0
        while let dir = stack.popLast() {
            visited += 1
            if visited % 256 == 0, Task.isCancelled { throw CancellationError() }
            let (found, subdirs) = visit(dir, device: device, progress: progress)
            matches += found
            stack += subdirs
        }
        return matches
    }

    /// Lists one directory, returning matching files and subdirectories to descend into.
    private func visit(_ dir: String, device: Int32, progress: ScanProgress?) -> ([LargeFile], [String]) {
        guard let entries = FSWalk.list(dir) else { return ([], []) }
        let cutoff = unusedSince?.timeIntervalSince1970
        var matches: [LargeFile] = []
        var subdirs: [String] = []
        var files = 0
        var bytes: Int64 = 0
        for entry in entries {
            let path = FSWalk.join(dir, entry.name)
            switch entry.kind {
            case .directory where entry.device == device:
                if !policy.isProtectedBundle(path) { subdirs.append(path) }
            case .file:
                files += 1
                bytes += entry.allocated
                guard entry.allocated >= minimumSize else { continue }
                if let cutoff, entry.lastUsed >= cutoff { continue }
                guard policy.canTrash(path) else { continue }
                matches.append(LargeFile(path: path, size: entry.allocated,
                                         lastUsed: Date(timeIntervalSince1970: entry.lastUsed)))
            default:
                continue
            }
        }
        progress?.add(files: files, bytes: bytes, at: dir)
        return (matches, subdirs)
    }
}
