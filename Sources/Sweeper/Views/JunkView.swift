import SwiftUI
import SweeperCore

struct JunkView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmClean = false
    @State private var expanded: Set<String> = []

    private var junk: JunkModel { model.junk }

    var body: some View {
        Group {
            if junk.isScanning {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large)
                    Text("Looking for junk…").font(.title3.weight(.semibold))
                    Text("Measuring caches, logs, build files and package downloads.")
                        .foregroundStyle(.secondary)
                }
            } else if !junk.hasScanned {
                EmptyState(symbol: "sparkles", title: "Find reclaimable space",
                           message: "Sweeper checks caches, logs, Xcode data, package manager downloads, node_modules and the Trash. Nothing is removed until you review it.",
                           action: ("Scan for Junk", { Task { await junk.scan() } }))
            } else {
                list
            }
        }
        .navigationTitle("Junk")
        .toolbar {
            ToolbarItemGroup {
                Button {
                    if let url = chooseFolder(prompt: "Use Folder") {
                        junk.projectsRoot = url
                        Task { await junk.scan() }
                    }
                } label: {
                    Label("node_modules Folder", systemImage: "folder.badge.gearshape")
                }
                .help("Folder searched for node_modules: \(junk.projectsRoot.path)")
                Button {
                    Task { await junk.scan() }
                } label: {
                    Label("Rescan", systemImage: "arrow.clockwise")
                }
                .disabled(junk.isScanning || junk.isCleaning)
            }
        }
        .confirmationDialog("Clean \(junk.selectedSize.formattedBytes)?", isPresented: $confirmClean) {
            Button(junk.selectionIncludesTrash ? "Clean and Empty Trash" : "Move to Trash", role: .destructive) {
                Task {
                    let emptied = junk.selectionIncludesTrash
                    let (report, freed) = await junk.cleanSelected()
                    model.show(report, freed: freed, emptied: emptied && !report.hasProblems)
                }
            }
        } message: {
            Text(junk.selectionIncludesTrash
                 ? "Selected items move to the Trash, and the Trash will be emptied permanently."
                 : "Selected items move to the Trash. Empty the Trash afterwards to free the space.")
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            List {
                ForEach(junk.results) { result in
                    CategoryRow(result: result, isExpanded: binding(for: result.id))
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: false))
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(junk.selectedSize.formattedBytes) selected")
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Text("\(junk.totalSize.formattedBytes) found in total")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if junk.isCleaning { ProgressView().controlSize(.small) }
                Button("Clean…") { confirmClean = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(junk.selection.isEmpty || junk.isCleaning)
            }
            .padding(16)
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(get: { expanded.contains(id) },
                set: { if $0 { expanded.insert(id) } else { expanded.remove(id) } })
    }
}

private struct CategoryRow: View {
    @Environment(AppModel.self) private var model
    let result: JunkResult
    @Binding var isExpanded: Bool

    private var junk: JunkModel { model.junk }

    var body: some View {
        header
        if isExpanded {
            ForEach(result.items.prefix(300)) { item in
                HStack {
                    Toggle(isOn: .init(get: { junk.selection.contains(item.path) },
                                       set: { _ in junk.toggle(item) })) {
                        Text(itemTitle(item)).lineLimit(1).truncationMode(.middle)
                    }
                    .disabled(result.category.source == .trash)
                    Spacer()
                    Text(item.size.formattedBytes).monospacedDigit().foregroundStyle(.secondary)
                    Button {
                        model.revealInFinder([item.path])
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .help("Reveal in Finder")
                }
                .padding(.leading, 62)
            }
            if result.items.count > 300 {
                Text("…and \(result.items.count - 300) more")
                    .foregroundStyle(.secondary)
                    .padding(.leading, 62)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(result.items.isEmpty)
            .opacity(result.items.isEmpty ? 0 : 1)
            Toggle(isOn: .init(get: { junk.isFullySelected(result) }, set: { _ in junk.toggle(result) })) {
                EmptyView()
            }
            .labelsHidden()
            .disabled(result.items.isEmpty)
            Image(systemName: result.category.symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(result.category.title).font(.headline)
                    if result.category.risk == .review {
                        Text("Review")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                Text(result.category.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Text(result.items.isEmpty ? "Nothing found" : result.size.formattedBytes)
                .font(result.items.isEmpty ? .callout : .headline)
                .foregroundStyle(result.items.isEmpty ? .secondary : .primary)
                .monospacedDigit()
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if !result.items.isEmpty { isExpanded.toggle() } }
    }

    private func itemTitle(_ item: JunkItem) -> String {
        switch result.category.source {
        case .nodeModules:
            return item.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        case .unavailableSimulators:
            return item.token?.split(separator: "|").last.map(String.init) ?? item.name
        default:
            return item.name
        }
    }
}
