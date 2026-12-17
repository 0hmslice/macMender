import SwiftUI

struct ClipboardSettingsView: View {
    @ObservedObject var appModel: AppModel

    private var clipboard: ClipboardHistoryService { appModel.clipboard }
    private var isPaused: Bool { appModel.store.config.safeModeEnabled }

    var body: some View {
        SettingsPage(section: .clipboard) {
            Section {
                SettingsRow(
                    title: statusTitle,
                    detail: "\(clipboard.entries.count) saved entries · \(clipboard.entries.filter(\.isPinned).count) pinned",
                    systemImage: SettingsSection.clipboard.symbolName,
                    tint: SettingsSection.clipboard.tint
                ) {
                    SettingsStatusBadge(title: badgeTitle, tone: statusTone)
                    Button("Open Clipboard") {
                        clipboard.show()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isPaused || !clipboard.isEnabled)
                }
            }

            Section {
                SettingsRow(title: "Screenshots", detail: "Capture and mark up a snip, even with history off.") {
                    Button("Quick Capture…") { appModel.selectedSection = .quickCapture }
                }
            }
            if let error = clipboard.archiveError { Text(error).foregroundStyle(.orange) }
            Section {
                SettingsToggle(
                    "Enable clipboard history",
                    detail: "Remember text, formatting, links, images and files.",
                    isOn: Binding(
                        get: { clipboard.isEnabled },
                        set: { clipboard.isEnabled = $0 }
                    )
                )

                SettingsRow(
                    title: "Shortcut",
                    detail: "Click, then press the keys you want."
                ) {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { clipboard.shortcut },
                            set: { clipboard.shortcut = $0 }
                        ),
                        defaultShortcut: .defaultClipboard,
                        isDisabled: !clipboard.isEnabled
                    )
                }
            } header: {
                Text("Activation")
            }

            HistoryOptions(history: clipboard)

            Section {
                if clipboard.entries.isEmpty {
                    Text(clipboard.isEnabled ? "Nothing yet. Copy an item and it appears here." : "Turn on clipboard history to start keeping what you copy.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(clipboard.entries.prefix(15)) { entry in
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: entry.isPinned ? "pin.fill" : entry.symbol)
                                .font(.system(size: 12))
                                .foregroundStyle(entry.isPinned ? SettingsSection.clipboard.tint : .secondary)
                                .frame(width: 18)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.previewText)
                                    .font(.callout)
                                    .lineLimit(1)
                                Text(entry.copiedAt, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Button("Copy") {
                                clipboard.copyOnly(entry)
                            }
                            .controlSize(.small)

                            Button {
                                clipboard.togglePin(entry)
                            } label: {
                                Image(systemName: entry.isPinned ? "pin.slash" : "pin")
                            }
                            .buttonStyle(.borderless)
                            .help(entry.isPinned ? "Unpin" : "Pin")

                            Button {
                                clipboard.delete(entry)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Delete")
                        }
                    }

                    if clipboard.entries.contains(where: { !$0.isPinned }) {
                        HStack {
                            Spacer()
                            Button("Clear Unpinned History", role: .destructive) {
                                clipboard.clearUnpinned()
                            }
                        }
                    }
                }
            } header: {
                Text("Recent and Pinned")
            }
        }
    }

    private var statusTitle: String {
        if isPaused { return "Clipboard history is paused" }
        if !clipboard.isEnabled { return "Clipboard history is off" }
        if clipboard.isHotkeyRegistered { return "Listening for \(clipboard.shortcut.displaySymbol)" }
        return "macOS already uses \(clipboard.shortcut.displaySymbol)"
    }

    private var badgeTitle: String {
        if isPaused { return "Paused" }
        if !clipboard.isEnabled { return "Off" }
        return clipboard.isHotkeyRegistered ? "Active" : "Conflict"
    }

    private var statusTone: MacMenderStatusTone {
        if isPaused { return .paused }
        if !clipboard.isEnabled { return .neutral }
        return clipboard.isHotkeyRegistered ? .active : .attention
    }
}
