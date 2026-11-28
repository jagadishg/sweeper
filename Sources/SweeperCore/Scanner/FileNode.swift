import Foundation

/// Immutable node of a scanned file tree. Children are sorted by size, largest first.
public final class FileNode: Identifiable, Hashable, Sendable {
    public enum Kind: Sendable, Equatable {
        case file
        case directory
        /// Stands in for many small files that were collapsed to save memory.
        case aggregate(count: Int)
    }

    public let name: String
    public let path: String
    public let size: Int64
    public let kind: Kind
    public let children: [FileNode]
    /// Number of files at or below this node.
    public let fileCount: Int
    /// True when part of the directory couldn't be read (permissions).
    public let isIncomplete: Bool

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path) }
    public var isDirectory: Bool { kind == .directory }
    public var isAggregate: Bool { if case .aggregate = kind { true } else { false } }

    public init(name: String, path: String, size: Int64, kind: Kind,
                children: [FileNode] = [], fileCount: Int = 1, isIncomplete: Bool = false) {
        self.name = name
        self.path = path
        self.size = size
        self.kind = kind
        self.children = children
        self.fileCount = fileCount
        self.isIncomplete = isIncomplete
    }

    /// Builds a directory node from its children, summing sizes and sorting.
    static func directory(name: String, path: String, children: [FileNode],
                          ownSize: Int64 = 0, isIncomplete: Bool = false) -> FileNode {
        let sorted = children.sorted { $0.size > $1.size }
        return FileNode(
            name: name, path: path,
            size: ownSize + sorted.reduce(0) { $0 + $1.size },
            kind: .directory, children: sorted,
            fileCount: sorted.reduce(0) { $0 + ($1.isDirectory ? $1.fileCount : ($1.isAggregate ? $1.fileCount : 1)) },
            isIncomplete: isIncomplete || sorted.contains { $0.isIncomplete }
        )
    }

    /// Returns a copy of the tree without the given paths, with sizes recomputed.
    /// Returns nil if this node itself was removed.
    public func removing(_ paths: Set<String>) -> FileNode? {
        if paths.contains(path) { return nil }
        guard isDirectory, paths.contains(where: { $0.hasPrefix(path + "/") }) else { return self }
        let kept = children.compactMap { $0.removing(paths) }
        let childSum = children.reduce(Int64(0)) { $0 + $1.size }
        return .directory(name: name, path: path, children: kept,
                          ownSize: size - childSum, isIncomplete: isIncomplete)
    }

    /// Finds the node at `path` inside this tree.
    public func node(at target: String) -> FileNode? {
        if target == path { return self }
        guard target.hasPrefix(path == "/" ? "/" : path + "/") else { return nil }
        for child in children where child.isDirectory || child.path == target {
            if let hit = child.node(at: target) { return hit }
        }
        return nil
    }

    public static func == (lhs: FileNode, rhs: FileNode) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
