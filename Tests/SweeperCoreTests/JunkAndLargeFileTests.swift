import Foundation
import Testing
@testable import SweeperCore

@Suite struct JunkScannerTests {
    @Test func findsCachesDerivedDataAndNodeModules() async throws {
        let tree = try TempTree()
        let home = tree.root.path
        try tree.file("Library/Caches/com.example.app/blob", bytes: 200_000)
        try tree.file("Library/Caches/com.apple.Safari/blob", bytes: 200_000)
        try tree.file("Library/Caches/Homebrew/downloads/x.tar.gz", bytes: 300_000)
        try tree.file("Library/Developer/Xcode/DerivedData/App-abc/Build/x.o", bytes: 400_000)
        try tree.file("code/web/node_modules/react/index.js", bytes: 50_000)
        try tree.file("code/web/node_modules/react/node_modules/inner/i.js", bytes: 50_000)
        try tree.file("code/.hidden/node_modules/x.js", bytes: 50_000)

        let scanner = JunkScanner(home: home)
        let byID = Dictionary(uniqueKeysWithValues: JunkCategory.all(home: home).map { ($0.id, $0) })
        let results = await scanner.scan([byID["user-caches"]!, byID["xcode-derived"]!,
                                          byID["node-modules"]!, byID["package-caches"]!])
        let items = Dictionary(uniqueKeysWithValues: results.map { ($0.category.id, $0.items.map(\.name)) })

        #expect(items["user-caches"] == ["com.example.app"], "Apple and claimed caches are skipped")
        #expect(items["xcode-derived"] == ["App-abc"])
        #expect(items["node-modules"]?.count == 1, "nested and hidden node_modules are skipped")
        #expect(items["package-caches"] == ["Homebrew"])
        #expect(results.allSatisfy { $0.size > 0 })
    }

    @Test func parsesSimctlOutput() throws {
        let json = """
        {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-15-0": [
            {"udid": "AAA", "name": "iPhone 13", "isAvailable": false},
            {"udid": "BBB", "name": "iPhone 14", "isAvailable": true}
        ]}}
        """
        let devices = try #require(SimctlDevices.unavailableUDIDs(from: Data(json.utf8)))
        #expect(devices.map(\.0) == ["AAA"])
    }
}

@Suite struct LargeFileFinderTests {
    @Test func findsFilesAboveThreshold() async throws {
        let tree = try TempTree()
        try tree.file("small.bin", bytes: 100_000)
        try tree.file("deep/er/big.bin", bytes: 3_000_000)
        try tree.file("Some.app/Contents/huge.bin", bytes: 3_000_000)

        let finder = LargeFileFinder(minimumSize: 1_000_000)
        let found = try await finder.find(in: tree.root)
        #expect(found.map(\.name) == ["big.bin"])
    }

    @Test func filtersByLastUse() async throws {
        let tree = try TempTree()
        let old = try tree.file("old.bin", bytes: 2_000_000)
        try tree.file("new.bin", bytes: 2_000_000)
        let longAgo = Date(timeIntervalSinceNow: -400 * 86_400)
        var times = [timeval(tv_sec: Int(longAgo.timeIntervalSince1970), tv_usec: 0),
                     timeval(tv_sec: Int(longAgo.timeIntervalSince1970), tv_usec: 0)]
        #expect(utimes(old.path, &times) == 0)

        let finder = LargeFileFinder(minimumSize: 1_000_000, unusedSince: Date(timeIntervalSinceNow: -180 * 86_400))
        let found = try await finder.find(in: tree.root)
        #expect(found.map(\.name) == ["old.bin"])
    }
}

@Suite struct BundleDetectionTests {
    @Test func realAppBundlesAreProtected() throws {
        let tree = try TempTree()
        try tree.file("Downloads/Tool.app/Contents/Info.plist", bytes: 10)
        try tree.dir("Library/Caches/com.example.app")
        let policy = SafetyPolicy(home: tree.root.path)
        #expect(!policy.canTrash(tree.path("Downloads/Tool.app")))
        #expect(policy.canTrash(tree.path("Library/Caches/com.example.app")))
    }
}
