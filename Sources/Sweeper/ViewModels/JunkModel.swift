import Foundation
import Observation
import SweeperCore

@MainActor @Observable
final class JunkModel {
    private(set) var results: [JunkResult] = []
    private(set) var isScanning = false
    private(set) var isCleaning = false
    /// Selected item paths.
    var selection: Set<String> = []
    var projectsRoot: URL = FileManager.default.homeDirectoryForCurrentUser
    private(set) var hasScanned = false

    let categories = JunkCategory.all()

    var selectedSize: Int64 {
        results.flatMap(\.items).filter { selection.contains($0.path) }.reduce(0) { $0 + $1.size }
    }

    var totalSize: Int64 { results.reduce(0) { $0 + $1.size } }

    var selectionIncludesTrash: Bool {
        results.first { $0.category.source == .trash }?.items.contains { selection.contains($0.path) } ?? false
    }

    func scan() async {
        isScanning = true
        defer { isScanning = false }
        let scanner = JunkScanner(projectsRoot: projectsRoot.path)
        results = await scanner.scan(categories)
        selection = Set(results.filter { $0.category.selectedByDefault }.flatMap { $0.items.map(\.path) })
        hasScanned = true
    }

    func isFullySelected(_ result: JunkResult) -> Bool {
        !result.items.isEmpty && result.items.allSatisfy { selection.contains($0.path) }
    }

    func toggle(_ result: JunkResult) {
        let paths = result.items.map(\.path)
        if isFullySelected(result) { selection.subtract(paths) } else { selection.formUnion(paths) }
    }

    func toggle(_ item: JunkItem) {
        if selection.contains(item.path) { selection.remove(item.path) } else { selection.insert(item.path) }
    }

    /// Cleans selected items category by category and returns a combined report.
    func cleanSelected() async -> (report: TrashReport, freed: Int64) {
        isCleaning = true
        defer { isCleaning = false }
        let cleaner = JunkCleaner()
        var combined = TrashReport()
        var freed: Int64 = 0
        for result in results {
            let items = result.items.filter { selection.contains($0.path) }
            guard !items.isEmpty else { continue }
            // Emptying the Trash is all-or-nothing.
            if result.category.source == .trash, items.count != result.items.count { continue }
            let report = await cleaner.clean(result.category, items: items)
            combined.trashed += report.trashed
            combined.refused += report.refused
            combined.failures += report.failures
            let done = Set(report.trashed)
            freed += items.filter { done.contains($0.path) }.reduce(0) { $0 + $1.size }
        }
        let removed = Set(combined.trashed)
        results = results.map { JunkResult(category: $0.category, items: $0.items.filter { !removed.contains($0.path) }) }
        selection.subtract(removed)
        return (combined, freed)
    }
}
