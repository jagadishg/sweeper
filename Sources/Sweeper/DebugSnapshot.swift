#if DEBUG
import AppKit
import SweeperCore

/// Dev aid: `SWEEPER_SNAPSHOT=out.png SWEEPER_SECTION=junk swift run Sweeper` renders the
/// window to a PNG after the screen settles, then quits. Optional `SWEEPER_SCAN=/path`.
@MainActor
enum DebugSnapshot {
    static func runIfRequested(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let output = env["SWEEPER_SNAPSHOT"] else { return }
        let requested = env["SWEEPER_SECTION"].flatMap(Section.init(rawValue:))
        let scan = env["SWEEPER_SCAN"].map { URL(fileURLWithPath: $0) }
        let delay = Double(env["SWEEPER_DELAY"] ?? "") ?? 4
        Task {
            try? await Task.sleep(for: .seconds(1))
            if let requested { model.section = requested }
            switch model.section {
            case .diskMap: if let scan { model.diskMap.scan(scan) }
            case .junk: await model.junk.scan()
            case .largeFiles:
                if let scan { model.largeFiles.root = scan }
                model.largeFiles.minimumSize = Int64(env["SWEEPER_MIN"] ?? "") ?? 100_000_000
                model.largeFiles.search()
            default: break
            }
            try? await Task.sleep(for: .seconds(delay))
            if let path = env["SWEEPER_OPEN"], let node = model.diskMap.root?.node(at: path) { model.diskMap.open(node) }
            if let requested { model.section = requested }
            try? await Task.sleep(for: .seconds(1))
            capture(to: URL(fileURLWithPath: output))
            NSApp.terminate(nil)
        }
    }

    private static func capture(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
              let frameView = window.contentView?.superview,
              let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else { return }
        frameView.cacheDisplay(in: frameView.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
