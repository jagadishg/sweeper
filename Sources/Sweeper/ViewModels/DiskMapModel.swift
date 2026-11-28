import Foundation
import Observation
import SweeperCore

@MainActor @Observable
final class DiskMapModel {
    enum Phase {
        case idle
        case scanning(ScanProgress.Snapshot)
        case done
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var root: FileNode?
    private(set) var rootURL: URL?
    /// Path of the folder currently shown; nil means the root.
    var focusPath: String?
    var selection: Set<String> = []
    private(set) var lastScanDuration: TimeInterval = 0

    private var scanTask: Task<Void, Never>?

    var focus: FileNode? {
        guard let root else { return nil }
        return focusPath.flatMap { root.node(at: $0) } ?? root
    }

    /// Nodes from the root down to the focused folder.
    var breadcrumb: [FileNode] {
        guard let root, let focus else { return [] }
        var trail: [FileNode] = [root]
        var current = root
        while current !== focus,
              let next = current.children.first(where: { $0.isDirectory && (focus.path == $0.path || focus.path.hasPrefix($0.path + "/")) }) {
            trail.append(next)
            current = next
        }
        return trail
    }

    var isScanning: Bool { if case .scanning = phase { true } else { false } }

    func scan(_ url: URL) {
        cancel()
        rootURL = url
        root = nil
        focusPath = nil
        selection = []
        let progress = ScanProgress()
        phase = .scanning(progress.snapshot)
        let started = Date()
        scanTask = Task {
            let ticker = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    if case .scanning = self.phase { self.phase = .scanning(progress.snapshot) }
                }
            }
            defer { ticker.cancel() }
            do {
                let tree = try await DirectoryScanner().scan(url, progress: progress)
                root = tree
                lastScanDuration = Date().timeIntervalSince(started)
                phase = .done
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        scanTask?.cancel()
        scanTask = nil
        if isScanning { phase = .idle }
    }

    func rescan() {
        if let rootURL { scan(rootURL) }
    }

    func open(_ node: FileNode) {
        guard node.isDirectory, !node.children.isEmpty else { return }
        focusPath = node.path
        selection = []
    }

    func goUp() {
        let trail = breadcrumb
        guard trail.count > 1 else { return }
        focusPath = trail[trail.count - 2].path
        selection = []
    }

    /// Drops trashed paths from the tree without rescanning.
    func remove(_ paths: [String]) {
        guard let root else { return }
        self.root = root.removing(Set(paths)) ?? root
        selection.subtract(paths)
        if let focusPath, self.root?.node(at: focusPath) == nil { self.focusPath = nil }
    }
}
