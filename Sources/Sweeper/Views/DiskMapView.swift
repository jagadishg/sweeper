import SwiftUI
import SweeperCore

struct DiskMapView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingTrash: [FileNode] = []
    @State private var sortOrder = [KeyPathComparator(\FileNode.size, order: .reverse)]

    private let policy = SafetyPolicy()

    private var diskMap: DiskMapModel { model.diskMap }

    var body: some View {
        content
            .navigationTitle("Disk Map")
            .navigationSubtitle(diskMap.rootURL?.path ?? "")
            .toolbar { toolbar }
            .confirmationDialog(trashTitle, isPresented: .init(get: { !pendingTrash.isEmpty },
                                                              set: { if !$0 { pendingTrash = [] } })) {
                Button("Move to Trash", role: .destructive) {
                    let nodes = pendingTrash
                    Task { await model.trash(paths: nodes.map(\.path), size: nodes.reduce(0) { $0 + $1.size }) }
                }
            } message: {
                Text(pendingTrash.prefix(5).map(\.name).joined(separator: "\n")
                     + (pendingTrash.count > 5 ? "\n…and \(pendingTrash.count - 5) more" : ""))
            }
    }

    @ViewBuilder private var content: some View {
        switch diskMap.phase {
        case .idle where diskMap.root == nil:
            EmptyState(symbol: "chart.pie", title: "Map your disk",
                       message: "Scan a folder to see what's using space.",
                       action: ("Scan Home Folder", { diskMap.scan(FileManager.default.homeDirectoryForCurrentUser) }))
        case let .scanning(snapshot):
            ScanningView(title: "Scanning \(diskMap.rootURL?.lastPathComponent ?? "")…",
                         snapshot: snapshot, cancel: diskMap.cancel)
        case let .failed(message):
            EmptyState(symbol: "exclamationmark.triangle", title: "Scan failed", message: message,
                       action: ("Try Again", diskMap.rescan))
        default:
            if let focus = diskMap.focus { map(focus) }
        }
    }

    private func map(_ focus: FileNode) -> some View {
        VStack(spacing: 0) {
            Breadcrumb(trail: diskMap.breadcrumb) { diskMap.focusPath = $0.path }
            Divider()
            HSplitView {
                SunburstView(focus: focus, canGoUp: diskMap.breadcrumb.count > 1,
                             onOpen: { diskMap.open($0) },
                             onSelect: { diskMap.selection = [$0.path] },
                             onUp: { diskMap.goUp() })
                    .padding(20)
                    .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
                    .animation(.easeInOut(duration: 0.2), value: focus.path)
                table(focus)
                    .frame(minWidth: 420, idealWidth: 520)
            }
            if focus.isIncomplete {
                Divider()
                Label("Some folders couldn't be read. Grant Full Disk Access for complete results.",
                      systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
        }
    }

    private func table(_ focus: FileNode) -> some View {
        @Bindable var diskMap = diskMap
        let rows = focus.children.sorted(using: sortOrder)
        return Table(rows, selection: $diskMap.selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { node in
                Label {
                    Text(node.name).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: node.isAggregate ? "square.stack.3d.up" : node.isDirectory ? "folder.fill" : "doc")
                        .foregroundStyle(node.isDirectory ? Color.accentColor : .secondary)
                }
            }
            .width(min: 160, ideal: 240)
            TableColumn("Size", value: \.size) { node in
                HStack(spacing: 8) {
                    UsageBar(fraction: focus.size > 0 ? Double(node.size) / Double(focus.size) : 0, height: 5)
                        .frame(width: 60)
                    Text(node.size.formattedBytes).monospacedDigit()
                }
            }
            .width(min: 130, ideal: 150)
            TableColumn("Files", value: \.fileCount) { node in
                Text(node.isDirectory || node.isAggregate ? node.fileCount.formatted() : "")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 50, ideal: 70)
        }
        .contextMenu(forSelectionType: String.self) { paths in
            let nodes = paths.compactMap { focus.node(at: $0) }.filter { !$0.isAggregate }
            if nodes.count == 1, let node = nodes.first, node.isDirectory {
                Button("Open") { diskMap.open(node) }
            }
            if !nodes.isEmpty {
                Button("Reveal in Finder") { model.revealInFinder(nodes.map(\.path)) }
                Divider()
                Button("Move to Trash…") { pendingTrash = nodes }
                    .disabled(!nodes.allSatisfy { policy.canTrash($0.path) })
            }
        } primaryAction: { paths in
            if paths.count == 1, let path = paths.first, let node = focus.node(at: path) {
                if node.isDirectory { diskMap.open(node) } else { model.revealInFinder([path]) }
            }
        }
        .onDeleteCommand {
            let nodes = diskMap.selection.compactMap { focus.node(at: $0) }.filter { !$0.isAggregate }
            if !nodes.isEmpty, nodes.allSatisfy({ policy.canTrash($0.path) }) { pendingTrash = nodes }
        }
    }

    private var trashTitle: String {
        let size = pendingTrash.reduce(0) { $0 + $1.size }
        return "Move \(pendingTrash.count == 1 ? "“\(pendingTrash[0].name)”" : "\(pendingTrash.count) items") (\(size.formattedBytes)) to the Trash?"
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                diskMap.goUp()
            } label: {
                Label("Up", systemImage: "chevron.up")
            }
            .disabled(diskMap.breadcrumb.count < 2)
            Button {
                if let url = chooseFolder(prompt: "Scan") { diskMap.scan(url) }
            } label: {
                Label("Choose Folder", systemImage: "folder.badge.plus")
            }
            Button(action: diskMap.rescan) {
                Label("Rescan", systemImage: "arrow.clockwise")
            }
            .disabled(diskMap.rootURL == nil || diskMap.isScanning)
        }
    }
}

private struct Breadcrumb: View {
    let trail: [FileNode]
    let select: (FileNode) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(trail.enumerated()), id: \.element.path) { index, node in
                    if index > 0 {
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    Button(node.name) { select(node) }
                        .buttonStyle(.plain)
                        .foregroundStyle(index == trail.count - 1 ? .primary : .secondary)
                        .fontWeight(index == trail.count - 1 ? .semibold : .regular)
                }
                Spacer()
                if let last = trail.last {
                    Text(last.size.formattedBytes).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }
}
