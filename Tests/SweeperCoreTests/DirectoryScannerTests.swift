import Foundation
import Testing
@testable import SweeperCore

@Suite struct DirectoryScannerTests {
    @Test func sumsAllocatedSizesAndSortsChildren() async throws {
        let tree = try TempTree()
        let big = try tree.file("a/big.bin", bytes: 3_000_000)
        let small = try tree.file("a/b/small.bin", bytes: 10_000)
        let mid = try tree.file("mid.bin", bytes: 1_000_000)

        let node = try await DirectoryScanner().scan(tree.root)
        let fileBytes = try [big, small, mid].map(TempTree.allocatedSize).reduce(0, +)

        #expect(node.size >= fileBytes)
        #expect(node.size < fileBytes + 64 * 1024, "only directory overhead on top of files")
        #expect(node.fileCount == 3)
        #expect(node.children.map(\.name) == ["a", "mid.bin"])
        #expect(node.node(at: tree.path("a/b/small.bin"))?.size == (try TempTree.allocatedSize(small)))
    }

    @Test func countsHardLinksOnce() async throws {
        let tree = try TempTree()
        let original = try tree.file("one/data.bin", bytes: 2_000_000)
        try tree.dir("two")
        try FileManager.default.linkItem(at: original, to: tree.root.appendingPathComponent("two/data.bin"))

        let node = try await DirectoryScanner().scan(tree.root)
        let once = try TempTree.allocatedSize(original)
        #expect(node.size < once * 2)
        #expect(node.fileCount == 1)
    }

    @Test func doesNotFollowSymlinks() async throws {
        let tree = try TempTree()
        let target = try tree.file("real/huge.bin", bytes: 4_000_000)
        try FileManager.default.createSymbolicLink(at: tree.root.appendingPathComponent("link"),
                                                   withDestinationURL: target.deletingLastPathComponent())
        let node = try await DirectoryScanner().scan(tree.root)
        #expect(node.size < (try TempTree.allocatedSize(target)) * 2)
    }

    @Test func collapsesManySmallFiles() async throws {
        let tree = try TempTree()
        for i in 0..<30 { try tree.file("many/f\(i)", bytes: 100 + i * 5000) }
        var options = ScanOptions()
        options.maxFilesPerDirectory = 10
        let node = try await DirectoryScanner(options: options).scan(tree.root)
        let many = try #require(node.node(at: tree.path("many")))
        #expect(many.children.count == 11)
        #expect(many.children.contains { $0.kind == .aggregate(count: 20) })
        #expect(many.fileCount == 30)
    }

    @Test func removingRecomputesSizes() async throws {
        let tree = try TempTree()
        try tree.file("x/keep.bin", bytes: 500_000)
        try tree.file("x/drop.bin", bytes: 1_500_000)
        let node = try await DirectoryScanner().scan(tree.root)
        let dropped = try #require(node.node(at: tree.path("x/drop.bin")))

        let pruned = try #require(node.removing([dropped.path]))
        #expect(pruned.size == node.size - dropped.size)
        #expect(pruned.node(at: tree.path("x/drop.bin")) == nil)
        #expect(pruned.node(at: tree.path("x/keep.bin")) != nil)
    }

    @Test func cancellationStopsTheScan() async throws {
        let tree = try TempTree()
        for i in 0..<50 { try tree.dir("d\(i)/e/f/g") }
        let task = Task { try await DirectoryScanner().scan(tree.root) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
