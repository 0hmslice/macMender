import SwiftUI

struct CleaningSettings: View {
    @ObservedObject var cleaner: MoleCleaner
    @State private var confirmation: [CleanupItem] = []
    @State private var confirming = false
    @State private var filter = ""

    private func total(_ items: [CleanupItem]) -> String {
        ByteCountFormatter.string(fromByteCount: items.reduce(0) { $0 + $1.size }, countStyle: .file)
    }

    private var visible: [CleanupItem] {
        cleaner.items.filter { filter.isEmpty || $0.url.lastPathComponent.localizedStandardContains(filter) }
    }

    var body: some View {
        SettingsPage(section: .cleaner) {
            CleaningDashboard(cleaner: cleaner)
                .onChange(of: cleaner.area) { filter = "" }
            Section {
                HStack {
                    Label("Mole Cleanup Preview", systemImage: "list.bullet.rectangle").fontWeight(.medium)
                    Spacer()
                    Button(cleaner.previewing ? "Preparing…" : "Preview") { cleaner.preview() }
                        .disabled(cleaner.busy)
                }
                Text("Preview system-wide suggestions without deleting anything. Updates Mole’s clean-list.txt.")
                    .foregroundStyle(.secondary).font(.callout)
                if let report = cleaner.report {
                    if let potential = report.potential {
                        LabeledContent("Mole’s estimated cleanup", value: potential).fontWeight(.medium)
                    }
                    if report.groups.isEmpty { Text("No recommendations in the report.") }
                    ForEach(Array(report.groups.enumerated()), id: \.offset) { _, group in
                        DisclosureGroup("\(group.name) (\(group.lines.count))") {
                            ForEach(Array(group.lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            if !cleaner.items.isEmpty {
                Section {
                    HStack {
                        TextField("Filter \(cleaner.area.rawValue.lowercased())", text: $filter)
                        Spacer()
                        Button("Clear") { cleaner.selected.removeAll() }.disabled(cleaner.selected.isEmpty)
                        Button("Review \(cleaner.selected.count) • \(total(cleaner.choices))") {
                            confirmation = cleaner.choices
                            confirming = true
                        }.disabled(cleaner.selected.isEmpty).buttonStyle(.borderedProminent)
                    }
                    if visible.isEmpty { Text("No matching items").foregroundStyle(.secondary) }
                    ForEach(visible) { item in
                        HStack {
                            Toggle(item.url.lastPathComponent, isOn: Binding(
                                get: { cleaner.selected.contains(item.id) },
                                set: { if $0 { cleaner.selected.insert(item.id) } else { cleaner.selected.remove(item.id) } }
                            )).toggleStyle(.checkbox).lineLimit(1).truncationMode(.middle).help(item.url.path)
                            Spacer()
                            Text(item.modified, style: .date).font(.callout).foregroundStyle(.secondary)
                            Text(item.formatted).monospacedDigit().frame(width: 80, alignment: .trailing)
                            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                                Image(systemName: "magnifyingglass")
                            }.buttonStyle(.borderless).help("Show in Finder")
                        }
                    }
                } header: { Text("Largest first") } footer: { Text("Filtering keeps selected items checked. Review includes all checked items.") }
                .disabled(cleaner.busy)
            }
        }
        .sheet(isPresented: $confirming) {
            VStack(alignment: .leading, spacing: 14) {
                Label("Move \(total(confirmation)) to Trash?", systemImage: "trash").font(.title2.bold())
                Text("Selected folders include all their contents. The Trash won’t be emptied.")
                List(confirmation) { item in
                    LabeledContent(item.url.lastPathComponent, value: item.formatted).help(item.url.path)
                }.frame(height: 210)
                HStack {
                    Spacer()
                    Button("Cancel") { confirming = false }.keyboardShortcut(.cancelAction)
                    Button("Move to Trash", role: .destructive) { confirming = false; cleaner.trash(confirmation) }
                }
            }.padding(24).frame(width: 490)
        }
    }
}
