import Foundation
import Observation
import SweeperCore

@MainActor @Observable
final class LargeFilesModel {
    enum Age: Int, CaseIterable, Identifiable {
        case any = 0, three = 3, six = 6, twelve = 12, twentyFour = 24
        var id: Int { rawValue }
        var label: String { self == .any ? "Any time" : "Not used in \(rawValue) months" }
        var cutoff: Date? {
            self == .any ? nil : Calendar.current.date(byAdding: .month, value: -rawValue, to: .now)
        }
    }

    static let sizeOptions: [Int64] = [50, 100, 250, 500, 1000, 5000].map { $0 * 1_000_000 }

    /// The standard sizes plus `current`, so the picker never shows a blank value.
    static func sizeOptions(including current: Int64) -> [Int64] {
        sizeOptions.contains(current) ? sizeOptions : (sizeOptions + [current]).sorted()
    }

    var root: URL = FileManager.default.homeDirectoryForCurrentUser
    var minimumSize: Int64 = 500_000_000
    var age: Age = .any
    var selection: Set<String> = []
    var sortOrder = [KeyPathComparator(\LargeFile.size, order: .reverse)]

    private(set) var files: [LargeFile] = []
    private(set) var isSearching = false
    private(set) var progress = ScanProgress.Snapshot()
    private(set) var hasSearched = false
    private var task: Task<Void, Never>?

    var sortedFiles: [LargeFile] { files.sorted(using: sortOrder) }
    var selectedSize: Int64 { files.filter { selection.contains($0.path) }.reduce(0) { $0 + $1.size } }

    func search() {
        task?.cancel()
        let finder = LargeFileFinder(minimumSize: minimumSize, unusedSince: age.cutoff)
        let root = root
        let tracker = ScanProgress()
        isSearching = true
        selection = []
        files = []
        task = Task {
            let ticker = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    self.progress = tracker.snapshot
                }
            }
            defer {
                ticker.cancel()
                isSearching = false
                hasSearched = true
            }
            let found = try? await finder.find(in: root, progress: tracker) { batch in
                await MainActor.run { self.files += batch }
            }
            if let found { files = found }
        }
    }

    func cancel() {
        task?.cancel()
    }

    func remove(_ paths: [String]) {
        let gone = Set(paths)
        files.removeAll { gone.contains($0.path) }
        selection.subtract(gone)
    }
}
