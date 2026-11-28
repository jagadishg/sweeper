import Foundation

/// Decides which paths Sweeper is ever allowed to move to the Trash.
public struct SafetyPolicy: Sendable {
    public let home: String

    public init(home: String = NSHomeDirectory()) {
        self.home = Self.resolve(home)
    }

    /// Whole subtrees that are never touched.
    var deniedPrefixes: [String] {
        [
            "/System", "/usr", "/bin", "/sbin", "/private/var/db", "/private/etc",
            "/Library", "/Applications", "/opt/homebrew/Cellar", "/cores",
            home + "/Library/Mobile Documents",
            home + "/Library/CloudStorage",
            home + "/Library/Containers/com.apple",
            home + "/Library/Group Containers",
            home + "/Library/Keychains",
            home + "/Library/Mail",
            home + "/Library/Messages",
            home + "/Library/Application Support/AddressBook",
            home + "/Applications",
        ]
    }

    /// Paths that must never be removed themselves, though their contents may be.
    var protectedExact: Set<String> {
        let homeFolders = ["", "/Desktop", "/Documents", "/Downloads", "/Library", "/Movies",
                           "/Music", "/Pictures", "/Public", "/Library/Caches", "/Library/Logs",
                           "/Library/Developer", "/Library/Application Support", "/.Trash"]
        return Set(["/", "/Users", "/Volumes", "/private", "/private/var"] + homeFolders.map { home + $0 })
    }

    /// Path components that mark a bundle or library that must stay intact.
    let protectedExtensions: Set<String> = [
        "app", "photoslibrary", "photolibrary", "musiclibrary", "tvlibrary", "aplibrary",
        "migratedphotolibrary", "fcpbundle", "logicx", "keychain", "keychain-db",
    ]

    public func canTrash(_ path: String) -> Bool {
        let resolved = Self.resolve(path)
        if protectedExact.contains(resolved) { return false }
        for prefix in deniedPrefixes where resolved == prefix || resolved.hasPrefix(prefix + "/") {
            return false
        }
        // Mounted volumes other than the boot disk are fine, but not the mount point itself.
        let components = resolved.split(separator: "/")
        if components.first == "Volumes", components.count <= 2 { return false }
        var prefix = ""
        for (index, component) in components.enumerated() {
            prefix += "/" + component
            let ext = (component as NSString).pathExtension.lowercased()
            guard protectedExtensions.contains(ext) else { continue }
            // "com.example.app" is a common cache folder name, so only real app bundles count.
            if ext != "app" { return false }
            let next = components.indices.contains(index + 1) ? components[index + 1] : nil
            if next == "Contents" || Self.isAppBundle(prefix) { return false }
        }
        return true
    }

    /// True for directories that shouldn't be descended into when hunting for removable files.
    public func isProtectedBundle(_ path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        guard protectedExtensions.contains(ext) else { return false }
        return ext != "app" || Self.isAppBundle(path)
    }

    static func isAppBundle(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path + "/Contents/Info.plist")
            || FileManager.default.fileExists(atPath: path + "/Contents/MacOS")
    }

    static func resolve(_ path: String) -> String {
        var url = URL(fileURLWithPath: path).standardizedFileURL
        // Resolve symlinks in the parent so a symlink itself can still be trashed.
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
        url = parent.appendingPathComponent(url.lastPathComponent)
        var resolved = url.path
        for alias in ["/var", "/etc", "/tmp"] where resolved == alias || resolved.hasPrefix(alias + "/") {
            resolved = "/private" + resolved
        }
        return resolved
    }
}
