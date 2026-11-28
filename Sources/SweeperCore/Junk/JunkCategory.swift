import Foundation

/// A kind of reclaimable data, such as caches or build artifacts.
public struct JunkCategory: Identifiable, Sendable, Hashable {
    public enum Risk: Sendable, Hashable {
        /// Regenerated automatically; safe to clear any time.
        case safe
        /// Usually fine, but worth a look (e.g. Xcode archives, node_modules).
        case review
    }

    public enum Source: Sendable, Hashable {
        /// Each child of these folders is one item.
        case childrenOf([String], excluding: Set<String> = [])
        /// Each existing path is one item.
        case paths([String])
        /// `node_modules` folders found under a root folder.
        case nodeModules
        /// Simulator devices that `simctl` reports as unavailable.
        case unavailableSimulators
        /// The user's Trash, which is emptied rather than trashed.
        case trash
    }

    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    public let risk: Risk
    public let source: Source

    public var selectedByDefault: Bool { risk == .safe }
}

extension JunkCategory {
    /// Cache folders that belong to more specific categories below.
    static let claimedCacheNames: Set<String> = ["Homebrew", "CocoaPods", "pip", "Yarn", "node-gyp"]

    public static func all(home: String = NSHomeDirectory()) -> [JunkCategory] {
        let lib = home + "/Library"
        let xcode = lib + "/Developer/Xcode"
        return [
            JunkCategory(
                id: "user-caches", title: "App caches",
                detail: "Cached data apps rebuild on demand. Apple system caches are skipped.",
                symbol: "internaldrive", risk: .safe,
                source: .childrenOf([lib + "/Caches"], excluding: claimedCacheNames)),
            JunkCategory(
                id: "user-logs", title: "Logs",
                detail: "Diagnostic logs written by apps.",
                symbol: "doc.text", risk: .safe,
                source: .childrenOf([lib + "/Logs"])),
            JunkCategory(
                id: "xcode-derived", title: "Xcode DerivedData",
                detail: "Build products and indexes. Xcode recreates them on the next build.",
                symbol: "hammer", risk: .safe,
                source: .childrenOf([xcode + "/DerivedData"])),
            JunkCategory(
                id: "xcode-device-support", title: "Device support files",
                detail: "Debug symbols copied from connected devices. Re-downloaded when a device connects.",
                symbol: "iphone", risk: .safe,
                source: .childrenOf(["iOS", "watchOS", "tvOS", "visionOS"].map { xcode + "/\($0) DeviceSupport" })),
            JunkCategory(
                id: "simulators", title: "Unavailable simulators",
                detail: "Simulators for runtimes that are no longer installed.",
                symbol: "ipad.and.iphone", risk: .safe,
                source: .unavailableSimulators),
            JunkCategory(
                id: "xcode-archives", title: "Xcode archives",
                detail: "Archived app builds. Keep the ones you need for crash symbolication.",
                symbol: "archivebox", risk: .review,
                source: .childrenOf([xcode + "/Archives"])),
            JunkCategory(
                id: "package-caches", title: "Package manager caches",
                detail: "Downloads cached by Homebrew, npm, Yarn, pnpm, pip, Gradle and CocoaPods.",
                symbol: "shippingbox", risk: .safe,
                source: .paths([
                    lib + "/Caches/Homebrew", home + "/.npm/_cacache", lib + "/Caches/Yarn",
                    lib + "/pnpm/store", lib + "/Caches/pip", home + "/.cache/pip",
                    home + "/.gradle/caches", lib + "/Caches/CocoaPods", lib + "/Caches/node-gyp",
                ])),
            JunkCategory(
                id: "node-modules", title: "node_modules folders",
                detail: "Installed JavaScript dependencies. Run your package manager to restore them.",
                symbol: "folder.badge.gearshape", risk: .review,
                source: .nodeModules),
            JunkCategory(
                id: "trash", title: "Trash",
                detail: "Items already in the Trash. Emptying it is permanent.",
                symbol: "trash", risk: .review,
                source: .trash),
        ]
    }
}

public struct JunkItem: Identifiable, Sendable, Hashable {
    public let path: String
    public let size: Int64
    /// Extra identifier needed to clean the item (simulator UDID).
    public let token: String?

    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }

    public init(path: String, size: Int64, token: String? = nil) {
        self.path = path
        self.size = size
        self.token = token
    }
}

public struct JunkResult: Identifiable, Sendable {
    public let category: JunkCategory
    public let items: [JunkItem]

    public init(category: JunkCategory, items: [JunkItem]) {
        self.category = category
        self.items = items
    }

    public var id: String { category.id }
    public var size: Int64 { items.reduce(0) { $0 + $1.size } }
}
