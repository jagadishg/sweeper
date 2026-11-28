import SwiftUI
import SweeperCore

struct LargeFilesView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingTrash: [LargeFile] = []

    private var finder: LargeFilesModel { model.largeFiles }

    var body: some View {
        @Bindable var finder = finder
        VStack(spacing: 0) {
            filters
            Divider()
            Group {
                if !finder.files.isEmpty {
                    VStack(spacing: 0) {
                        table
                        Divider()
                        footer
                    }
                } else if finder.isSearching {
                    ScanningView(title: "Searching \(finder.root.lastPathComponent)…",
                                 snapshot: finder.progress, cancel: finder.cancel)
                } else if !finder.hasSearched {
                    EmptyState(symbol: "doc.badge.ellipsis", title: "Find large and forgotten files",
                               message: "Pick a size and age, then search. Results are only moved to the Trash after you confirm.",
                               action: ("Search", finder.search))
                } else {
                    EmptyState(symbol: "checkmark.circle", title: "No matching files",
                               message: "Try a smaller size or a different folder.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Large Files")
        .confirmationDialog("Move \(pendingTrash.count) file\(pendingTrash.count == 1 ? "" : "s") (\(pendingTrash.reduce(0) { $0 + $1.size }.formattedBytes)) to the Trash?",
                            isPresented: .init(get: { !pendingTrash.isEmpty }, set: { if !$0 { pendingTrash = [] } })) {
            Button("Move to Trash", role: .destructive) {
                let files = pendingTrash
                Task { await model.trash(paths: files.map(\.path), size: files.reduce(0) { $0 + $1.size }) }
            }
        } message: {
            Text(pendingTrash.prefix(5).map(\.name).joined(separator: "\n")
                 + (pendingTrash.count > 5 ? "\n…and \(pendingTrash.count - 5) more" : ""))
        }
    }

    private var filters: some View {
        @Bindable var finder = finder
        return HStack(spacing: 14) {
            Button {
                if let url = chooseFolder(prompt: "Search") { finder.root = url }
            } label: {
                Label(finder.root.lastPathComponent, systemImage: "folder")
            }
            Picker("Larger than", selection: $finder.minimumSize) {
                ForEach(LargeFilesModel.sizeOptions(including: finder.minimumSize), id: \.self) {
                    Text($0.formattedBytes).tag($0)
                }
            }
            .fixedSize()
            Picker("Last used", selection: $finder.age) {
                ForEach(LargeFilesModel.Age.allCases) { Text($0.label).tag($0) }
            }
            .fixedSize()
            Spacer()
            if finder.isSearching {
                ProgressView().controlSize(.small)
                Button("Stop", action: finder.cancel)
            } else {
                Button("Search", action: finder.search).keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var table: some View {
        @Bindable var finder = finder
        return Table(finder.sortedFiles, selection: $finder.selection, sortOrder: $finder.sortOrder) {
            TableColumn("Name", value: \.name) { file in
                Label {
                    Text(file.name).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                        .resizable()
                        .frame(width: 16, height: 16)
                }
            }
            TableColumn("Folder", value: \.folder) { file in
                Text(file.folder.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .foregroundStyle(.secondary)
            }
            TableColumn("Last used", value: \.lastUsed) { file in
                Text(file.lastUsed.relativeDescription).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110)
            TableColumn("Size", value: \.size) { file in
                Text(file.size.formattedBytes).monospacedDigit()
            }
            .width(min: 70, ideal: 90)
        }
        .contextMenu(forSelectionType: String.self) { paths in
            let files = finder.files.filter { paths.contains($0.path) }
            if !files.isEmpty {
                Button("Reveal in Finder") { model.revealInFinder(files.map(\.path)) }
                Divider()
                Button("Move to Trash…") { pendingTrash = files }
            }
        } primaryAction: { paths in
            model.revealInFinder(Array(paths))
        }
        .onDeleteCommand {
            pendingTrash = finder.files.filter { finder.selection.contains($0.path) }
        }
    }

    private var footer: some View {
        HStack {
            Text("\(finder.files.count) files · \(finder.files.reduce(0) { $0 + $1.size }.formattedBytes)"
                 + (finder.isSearching ? " · searched \(finder.progress.files.formatted()) files…" : ""))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            if !finder.selection.isEmpty {
                Text("\(finder.selection.count) selected · \(finder.selectedSize.formattedBytes)").monospacedDigit()
            }
            Button("Move to Trash…") {
                pendingTrash = finder.files.filter { finder.selection.contains($0.path) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(finder.selection.isEmpty)
        }
        .padding(14)
    }
}
