import AppKit
import SwiftUI
import SweeperCore

@main
struct SweeperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Sweeper") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refresh()
                }
                #if DEBUG
                .onAppear { DebugSnapshot.runIfRequested(model) }
                #endif
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Scan") {
                Button("Scan Home Folder") {
                    model.section = .diskMap
                    model.diskMap.scan(FileManager.default.homeDirectoryForCurrentUser)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Rescan") { model.diskMap.rescan() }
                    .keyboardShortcut("r")
                    .disabled(model.diskMap.rootURL == nil)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable via `swift run`.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Section.allCases, selection: $model.section) { section in
                Label(section.title, systemImage: section.symbol).tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                if !model.hasFullDiskAccess {
                    FullDiskAccessBanner()
                }
                Group {
                    switch model.section ?? .overview {
                    case .overview: OverviewView()
                    case .diskMap: DiskMapView()
                    case .junk: JunkView()
                    case .largeFiles: LargeFilesView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .bottom) { NoticeBar() }
        }
        .confirmationDialog("Empty the Trash?", isPresented: $model.confirmEmptyTrash) {
            Button("Empty Trash", role: .destructive) { Task { await model.emptyTrash() } }
        } message: {
            Text("Items in the Trash will be deleted permanently. This can't be undone.")
        }
    }
}
