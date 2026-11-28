import Darwin
import Foundation

public enum Permissions {
    /// Reading the TCC database only works with Full Disk Access, so it's a reliable probe.
    public static var hasFullDiskAccess: Bool {
        let fd = open("/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }
}

public struct VolumeInfo: Identifiable, Sendable, Hashable {
    public let url: URL
    public let name: String
    public let total: Int64
    public let available: Int64
    public let isInternal: Bool

    public var id: URL { url }
    public var used: Int64 { max(0, total - available) }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    /// The folder to scan for this volume. The boot volume's user data lives on the Data volume.
    public var scanURL: URL {
        url.path == "/" ? URL(fileURLWithPath: "/System/Volumes/Data") : url
    }

    public static func mounted() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey,
                                      .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.volumeIsBrowsable != false,
                  let total = values.volumeTotalCapacity, total > 0 else { return nil }
            let available = values.volumeAvailableCapacityForImportantUsage
                ?? Int64(values.volumeAvailableCapacity ?? 0)
            return VolumeInfo(url: url, name: values.volumeName ?? url.lastPathComponent,
                              total: Int64(total), available: available,
                              isInternal: values.volumeIsInternal ?? false)
        }
    }
}
