import Foundation

public struct TrashReport: Sendable {
    public var trashed: [String] = []
    public var refused: [String] = []
    public var failures: [(path: String, message: String)] = []

    public init() {}

    public var hasProblems: Bool { !refused.isEmpty || !failures.isEmpty }
}

/// Moves items to the Trash, refusing anything the safety policy rejects.
public struct Trasher: Sendable {
    public let policy: SafetyPolicy

    public init(policy: SafetyPolicy = SafetyPolicy()) {
        self.policy = policy
    }

    public func trash(_ paths: [String]) async -> TrashReport {
        await Task.detached(priority: .userInitiated) {
            var report = TrashReport()
            let fm = FileManager()
            for path in paths {
                guard policy.canTrash(path) else {
                    report.refused.append(path)
                    continue
                }
                do {
                    try fm.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                    report.trashed.append(path)
                } catch {
                    report.failures.append((path, error.localizedDescription))
                }
            }
            return report
        }.value
    }

    /// The user's Trash folder on the boot volume.
    public static var trashURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
    }

    /// Permanently deletes everything in the user's Trash. Callers must confirm with the user first.
    public func emptyTrash() async -> TrashReport {
        await Task.detached(priority: .userInitiated) {
            var report = TrashReport()
            let fm = FileManager()
            let items: [URL]
            do {
                items = try fm.contentsOfDirectory(at: Self.trashURL, includingPropertiesForKeys: nil)
            } catch {
                report.failures.append((Self.trashURL.path, error.localizedDescription))
                return report
            }
            for item in items {
                do {
                    try fm.removeItem(at: item)
                    report.trashed.append(item.path)
                } catch {
                    report.failures.append((item.path, error.localizedDescription))
                }
            }
            return report
        }.value
    }
}
