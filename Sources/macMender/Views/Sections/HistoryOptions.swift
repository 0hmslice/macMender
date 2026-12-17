import SwiftUI

struct HistoryOptions: View {
    @ObservedObject var history: ClipboardHistoryService

    var body: some View {
        Section {
            Picker("Recent items", selection: $history.limit) {
                ForEach([25, 50, 100, 250, 500], id: \.self) { Text(String($0)) }
            }
            Picker("Remove unpinned items after", selection: $history.days) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            SettingsRow(title: "Ignore apps", detail: "Skip copies while these apps are in front.") {
                Button("Add App…") {
                    let panel = NSOpenPanel()
                    panel.directoryURL = .applicationDirectory
                    panel.allowedContentTypes = [.application]
                    if panel.runModal() == .OK, let url = panel.url,
                       let id = Bundle(url: url)?.bundleIdentifier, !history.excluded.contains(id) {
                        history.excluded.append(id)
                    }
                }
            }
            ForEach(history.excluded, id: \.self) { id in
                HStack {
                    Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent ?? id)
                    Spacer()
                    Button("Remove") { history.excluded.removeAll { $0 == id } }
                }
            }
        } header: {
            Text("Retention and privacy")
        } footer: {
            SettingsFooter("Recent items share 64 MB. Pins stay until deleted. History is encrypted on this Mac. Image text is indexed locally. Files are saved as references. Private clipboard markers are respected, but unmarked secrets can still be saved.")
        }
    }
}
