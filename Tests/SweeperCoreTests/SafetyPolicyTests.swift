import Foundation
import Testing
@testable import SweeperCore

@Suite struct SafetyPolicyTests {
    let policy = SafetyPolicy(home: "/Users/test")

    @Test(arguments: [
        "/", "/System/Library/Fonts/a.ttf", "/usr/bin/ls", "/bin", "/Library/Caches/x",
        "/Applications/Safari.app", "/Users/test", "/Users/test/Documents", "/Users/test/Library",
        "/Users/test/Library/Caches", "/Users/test/Library/Mobile Documents/x",
        "/Users/test/Pictures/Photos Library.photoslibrary/database",
        "/Users/test/Downloads/Thing.app/Contents/MacOS/Thing", "/Users/test/Downloads/Thing.app/Contents", "/Volumes/External",
        "/private/var/db/x", "/var/db/x", "/Users/test/Library/Mail/V10",
    ])
    func refuses(_ path: String) {
        #expect(!policy.canTrash(path))
    }

    @Test(arguments: [
        "/Users/test/Library/Caches/com.example.app", "/Users/test/Downloads/movie.mov",
        "/Users/test/Library/Developer/Xcode/DerivedData/App-abc", "/Users/test/code/app/node_modules",
        "/Volumes/External/old.dmg", "/private/tmp/scratch",
    ])
    func allows(_ path: String) {
        #expect(policy.canTrash(path))
    }

    @Test func refusesTraversalTricks() {
        #expect(!policy.canTrash("/Users/test/Downloads/../../../System/x"))
        #expect(!policy.canTrash("/Users/test/Library/Caches/.."))
    }

    @Test func trasherRefusesDeniedPaths() async {
        let report = await Trasher(policy: policy).trash(["/System/Library", "/Users/test"])
        #expect(report.trashed.isEmpty)
        #expect(report.refused.count == 2)
    }

    @Test func trasherMovesFilesToTrash() async throws {
        let tree = try TempTree()
        let file = try tree.file("victim.txt", bytes: 10)
        let report = await Trasher().trash([file.path])
        #expect(report.trashed == [file.path])
        #expect(!FileManager.default.fileExists(atPath: file.path))
        // Clean up what we put in the Trash.
        // Listing ~/.Trash needs Full Disk Access, so this is best effort.
        let trashed = (try? FileManager.default.contentsOfDirectory(at: Trasher.trashURL, includingPropertiesForKeys: nil)) ?? []
        for url in trashed where url.lastPathComponent.hasPrefix("victim") { try? FileManager.default.removeItem(at: url) }
    }
}
