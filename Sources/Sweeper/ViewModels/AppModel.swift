import AppKit
import Observation
import SweeperCore

enum Section: String, CaseIterable, Identifiable {
    case overview, diskMap, junk, largeFiles
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .diskMap: "Disk Map"
        case .junk: "Junk"
        case .largeFiles: "Large Files"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .diskMap: "chart.pie"
        case .junk: "sparkles"
        case .largeFiles: "doc.badge.ellipsis"
        }
    }
}

/// A short-lived message shown after a cleanup.
struct Notice: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
    var offersEmptyTrash = false
}

@MainActor @Observable
final class AppModel {
    var section: Section? = .overview
    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    var volumes: [VolumeInfo] = VolumeInfo.mounted()
    var notice: Notice?
    var confirmEmptyTrash = false

    let diskMap = DiskMapModel()
    let junk = JunkModel()
    let largeFiles = LargeFilesModel()

    var bootVolume: VolumeInfo? { volumes.first { $0.url.path == "/" } ?? volumes.first }

    func refresh() {
        hasFullDiskAccess = Permissions.hasFullDiskAccess
        volumes = VolumeInfo.mounted()
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    func show(_ report: TrashReport, freed: Int64? = nil, emptied: Bool = false) {
        refresh()
        if report.hasProblems {
            let count = report.refused.count + report.failures.count
            let first = report.failures.first.map { ": \($0.message)" } ?? ""
            notice = Notice(text: "\(count) item\(count == 1 ? "" : "s") couldn't be removed\(first)", isError: true)
        } else if emptied {
            notice = Notice(text: "Trash emptied.", isError: false)
        } else {
            let size = freed.map { " (\($0.formattedBytes))" } ?? ""
            notice = Notice(text: "Moved \(report.trashed.count) item\(report.trashed.count == 1 ? "" : "s")\(size) to the Trash. Empty it to free the space.",
                            isError: false, offersEmptyTrash: true)
        }
    }

    func trash(paths: [String], size: Int64) async {
        let report = await Trasher().trash(paths)
        diskMap.remove(report.trashed)
        largeFiles.remove(report.trashed)
        show(report, freed: size)
    }

    func emptyTrash() async {
        let report = await Trasher().emptyTrash()
        show(report, emptied: true)
    }

    func revealInFinder(_ paths: [String]) {
        NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
    }
}
