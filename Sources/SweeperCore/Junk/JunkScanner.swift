import Foundation

/// Measures each junk category and lists its removable items.
public struct JunkScanner: Sendable {
    public var home: String
    /// Folder searched for `node_modules`.
    public var projectsRoot: String
    public var policy: SafetyPolicy

    public init(home: String = NSHomeDirectory(), projectsRoot: String? = nil) {
        self.home = home
        self.projectsRoot = projectsRoot ?? home
        self.policy = SafetyPolicy(home: home)
    }

    public func scan(_ categories: [JunkCategory]) async -> [JunkResult] {
        await withTaskGroup(of: (Int, JunkResult).self) { group in
            for (index, category) in categories.enumerated() {
                group.addTask { (index, await scan(category)) }
            }
            var results: [(Int, JunkResult)] = []
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    public func scan(_ category: JunkCategory) async -> JunkResult {
        let items: [JunkItem]
        switch category.source {
        case let .childrenOf(folders, excluding):
            let paths = folders.flatMap { folder in
                (FSWalk.list(folder) ?? [])
                    .filter { !excluding.contains($0.name) && !$0.name.hasPrefix("com.apple.") && $0.name != ".DS_Store" }
                    .map { FSWalk.join(folder, $0.name) }
            }
            items = await measure(paths)
        case let .paths(paths):
            items = await measure(paths.filter { FSWalk.stat($0) != nil })
        case .nodeModules:
            items = await measure(NodeModulesFinder.find(in: projectsRoot, home: home))
        case .unavailableSimulators:
            items = await unavailableSimulators()
        case .trash:
            let trash = Trasher.trashURL.path
            items = await measure((FSWalk.list(trash) ?? []).map { FSWalk.join(trash, $0.name) },
                                  checkPolicy: false)
        }
        return JunkResult(category: category, items: items.sorted { $0.size > $1.size })
    }

    private func measure(_ paths: [String], checkPolicy: Bool = true) async -> [JunkItem] {
        let scanner = DirectoryScanner()
        return await withTaskGroup(of: JunkItem?.self) { group in
            for path in paths where !checkPolicy || policy.canTrash(path) {
                group.addTask {
                    let size = await scanner.totalSize(of: URL(fileURLWithPath: path))
                    return size > 0 ? JunkItem(path: path, size: size) : nil
                }
            }
            var items: [JunkItem] = []
            for await item in group { if let item { items.append(item) } }
            return items
        }
    }

    private func unavailableSimulators() async -> [JunkItem] {
        guard let data = try? await Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "unavailable", "-j"]),
              let devices = SimctlDevices.unavailableUDIDs(from: data) else { return [] }
        let root = home + "/Library/Developer/CoreSimulator/Devices"
        let scanner = DirectoryScanner()
        var items: [JunkItem] = []
        for (udid, name) in devices {
            let path = FSWalk.join(root, udid)
            let size = await scanner.totalSize(of: URL(fileURLWithPath: path))
            items.append(JunkItem(path: path, size: size, token: "\(udid)|\(name)"))
        }
        return items
    }
}

/// Removes junk items, using the right mechanism for each category.
public struct JunkCleaner: Sendable {
    public var trasher = Trasher()

    public init() {}

    public func clean(_ category: JunkCategory, items: [JunkItem]) async -> TrashReport {
        switch category.source {
        case .trash:
            return await trasher.emptyTrash()
        case .unavailableSimulators:
            var report = TrashReport()
            do {
                _ = try await Shell.run("/usr/bin/xcrun", ["simctl", "delete", "unavailable"])
                report.trashed = items.map(\.path)
            } catch {
                report.failures = items.map { ($0.path, error.localizedDescription) }
            }
            return report
        default:
            return await trasher.trash(items.map(\.path))
        }
    }
}

enum SimctlDevices {
    /// Parses `simctl list devices -j` output into (udid, name) pairs.
    static func unavailableUDIDs(from data: Data) -> [(String, String)]? {
        struct Listing: Decodable {
            struct Device: Decodable { let udid: String; let name: String; let isAvailable: Bool? }
            let devices: [String: [Device]]
        }
        guard let listing = try? JSONDecoder().decode(Listing.self, from: data) else { return nil }
        return listing.devices.values.flatMap { $0 }
            .filter { $0.isAvailable == false }
            .map { ($0.udid, $0.name) }
    }
}

enum NodeModulesFinder {
    /// Finds top-level `node_modules` folders, skipping hidden folders, ~/Library and nested modules.
    static func find(in root: String, home: String, maxDepth: Int = 8) -> [String] {
        var found: [String] = []
        let skip: Set<String> = [home + "/Library", home + "/.Trash", "/System", "/Library", "/Applications"]
        func walk(_ path: String, depth: Int) {
            guard depth <= maxDepth, !skip.contains(path), let entries = FSWalk.list(path) else { return }
            for entry in entries where entry.kind == .directory {
                let child = FSWalk.join(path, entry.name)
                if entry.name == "node_modules" {
                    found.append(child)
                } else if !entry.name.hasPrefix("."), !entry.name.hasSuffix(".app") {
                    walk(child, depth: depth + 1)
                }
            }
        }
        walk(root, depth: 0)
        return found
    }
}

enum Shell {
    struct Failure: LocalizedError {
        let status: Int32
        let output: String
        var errorDescription: String? { output.isEmpty ? "Exited with status \(status)" : output }
    }

    static func run(_ executable: String, _ arguments: [String]) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            let out = Pipe(), err = Pipe()
            process.standardOutput = out
            process.standardError = err
            process.terminationHandler = { proc in
                let data = out.fileHandleForReading.readDataToEndOfFile()
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: data)
                } else {
                    let message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    continuation.resume(throwing: Failure(status: proc.terminationStatus,
                                                          output: message.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}
