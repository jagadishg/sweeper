import Foundation
import os

/// Thread-safe counters that the UI can poll while a scan runs.
public final class ScanProgress: Sendable {
    public struct Snapshot: Sendable, Equatable {
        public var files = 0
        public var bytes: Int64 = 0
        public var currentPath = ""

        public init() {}
    }

    private let state = OSAllocatedUnfairLock(initialState: Snapshot())

    public init() {}

    public var snapshot: Snapshot { state.withLock { $0 } }

    func add(files: Int, bytes: Int64, at path: String) {
        state.withLock {
            $0.files += files
            $0.bytes += bytes
            $0.currentPath = path
        }
    }
}
