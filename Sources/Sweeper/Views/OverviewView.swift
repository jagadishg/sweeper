import SwiftUI
import SweeperCore

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let boot = model.bootVolume {
                    BootVolumeCard(volume: boot)
                }

                Text("Quick actions").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                    ActionCard(symbol: "house", title: "Scan Home Folder",
                               detail: "See which folders take the most space.") {
                        model.section = .diskMap
                        model.diskMap.scan(FileManager.default.homeDirectoryForCurrentUser)
                    }
                    ActionCard(symbol: "sparkles", title: "Find Junk",
                               detail: model.junk.hasScanned
                                   ? "\(model.junk.totalSize.formattedBytes) reclaimable"
                                   : "Caches, logs, build files and more.") {
                        model.section = .junk
                        if !model.junk.hasScanned { Task { await model.junk.scan() } }
                    }
                    ActionCard(symbol: "doc.badge.ellipsis", title: "Find Large Files",
                               detail: "Files over 500 MB in your home folder.") {
                        model.section = .largeFiles
                        if !model.largeFiles.hasSearched { model.largeFiles.search() }
                    }
                }

                let others = model.volumes.filter { $0.id != model.bootVolume?.id }
                if !others.isEmpty {
                    Text("Other volumes").font(.headline)
                    ForEach(others) { volume in
                        VolumeRow(volume: volume)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
    }
}

private struct BootVolumeCard: View {
    @Environment(AppModel.self) private var model
    let volume: VolumeInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "internaldrive.fill").font(.title).foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text(volume.name).font(.title2.weight(.semibold))
                    Text("\(volume.total.formattedBytes) total").foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(volume.available.formattedBytes)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("available").foregroundStyle(.secondary)
                }
            }
            UsageBar(fraction: volume.usedFraction, height: 14)
            HStack {
                Text("\(volume.used.formattedBytes) used")
                Spacer()
                Text(volume.usedFraction.formatted(.percent.precision(.fractionLength(0))) + " full")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            HStack {
                Spacer()
                Button("Scan Entire Disk") {
                    model.section = .diskMap
                    model.diskMap.scan(volume.scanURL)
                }
            }
        }
        .padding(20)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct ActionCard: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.tint.opacity(hovering ? 0.6 : 0), lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct VolumeRow: View {
    @Environment(AppModel.self) private var model
    let volume: VolumeInfo

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: volume.isInternal ? "internaldrive" : "externaldrive")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(volume.name).font(.headline)
                    Spacer()
                    Text("\(volume.available.formattedBytes) free of \(volume.total.formattedBytes)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                UsageBar(fraction: volume.usedFraction, height: 6)
            }
            Button("Scan") {
                model.section = .diskMap
                model.diskMap.scan(volume.scanURL)
            }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }
}
