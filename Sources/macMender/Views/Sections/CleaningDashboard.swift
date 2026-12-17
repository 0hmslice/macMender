import SwiftUI

struct CleaningDashboard: View {
    @ObservedObject var cleaner: MoleCleaner
    @State private var disk: URLResourceValues?
    private var total: Int64 { cleaner.results.values.reduce(0) { $0 + $1.bytes } }

    private func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    var body: some View {
        Section {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(cleaner.results.isEmpty ? "Scan with Mole" : bytes(total))
                            .font(.title.bold()).monospacedDigit()
                        Text(status).foregroundStyle(.secondary).font(.callout)
                    }
                    Spacer()
                    if cleaner.scanning {
                        ProgressView().controlSize(.small)
                        Button("Cancel") { cleaner.cancel() }
                    } else {
                        Button("Scan All") { cleaner.scan(all: true) }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .disabled(cleaner.busy)
                            .help("Scan all four folders, including Downloads")
                    }
                }
                if let free = disk?.volumeAvailableCapacity, let capacity = disk?.volumeTotalCapacity, capacity > 0 {
                    VStack(spacing: 5) {
                        ProgressView(value: Double(capacity - free), total: Double(capacity)).tint(.teal)
                        HStack {
                            Text("\(bytes(Int64(capacity - free))) used")
                            Spacer()
                            Text("\(bytes(Int64(free))) available")
                        }.font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(CleanupArea.allCases) { location in tile(location) }
                }
                .disabled(cleaner.busy)
            }.padding(.vertical, 6)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("~/\(cleaner.area.relative)").fontWeight(.medium)
                    Text(cleaner.area.hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(cleaner.results[cleaner.area] == nil ? "Scan" : "Scan Again") { cleaner.scan() }
                    .disabled(cleaner.busy)
            }
            if let scan = cleaner.results[cleaner.area] {
                if let message = scan.message {
                    Label(message, systemImage: "info.circle").textSelection(.enabled)
                    if scan.denied && cleaner.area == .installers {
                        Button("Open Files and Folders Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                } else if scan.items.isEmpty {
                    Text("No eligible items in this folder.").foregroundStyle(.secondary)
                }
                if !scan.skipped.isEmpty {
                    DisclosureGroup("Skipped \(scan.skipped.count) items Mole couldn’t fully read") {
                        Text("Only fully scanned items are available for review. You can leave protected folders alone.")
                            .font(.callout).foregroundStyle(.secondary)
                        Text(scan.skipped.joined(separator: " · ")).textSelection(.enabled).font(.caption)
                    }
                }
            }
            if let notice = cleaner.notice { Text(notice).textSelection(.enabled) }
        }
        .onAppear { refreshDisk() }
        .onChange(of: cleaner.busy) { if !cleaner.busy { refreshDisk() } }
    }

    private func refreshDisk() {
        disk = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
    }

    private var status: String {
        if cleaner.previewing { return "Preparing Mole preview…" }
        if let area = cleaner.current { return "Scanning \(area.rawValue.lowercased())…" }
        if cleaner.busy { return "Working…" }
        if cleaner.results.isEmpty { return "Choose a folder or scan all four. Nothing moves until you confirm." }
        let count = cleaner.results.values.reduce(0) { $0 + $1.items.count }
        return "\(count) items available for review across scanned folders"
    }

    private func tile(_ area: CleanupArea) -> some View {
        let chosen = cleaner.area == area
        let result = cleaner.results[area]
        let tint: Color = switch area {
        case .caches: .blue
        case .logs: .orange
        case .builds: .indigo
        case .installers: .teal
        }
        return Button {
            cleaner.area = area
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    SettingsIconTile(systemImage: area.symbol, tint: tint, size: 24)
                    Spacer()
                    if chosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                }
                Text(area.rawValue).font(.callout.weight(.semibold))
                Text(result.map { $0.message != nil && $0.items.isEmpty ? "Check folder" : bytes($0.bytes) } ?? "Not scanned")
                    .foregroundStyle(.secondary).font(.callout).monospacedDigit()
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(chosen ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(chosen ? Color.accentColor : .clear, lineWidth: 1.5) }
            .contentShape(.rect)
        }.buttonStyle(.plain).accessibilityLabel(area.rawValue).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
