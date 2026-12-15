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
                    Button("Open Popover") {
                        clipboard.show()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isPaused)
                }
            }

            Section {
                SettingsToggle(
                    "Enable clipboard history",
                    detail: "Tracks copied text and links locally using a coalesced background check, pausing during sleep.",
                    isOn: Binding(
                        get: { clipboard.isEnabled },
                        set: { clipboard.isEnabled = $0 }
                    )
                )

                SettingsRow(
                    title: "Clipboard Shortcut",
                    detail: "Click to record any modifier + key combination."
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
            } footer: {
                SettingsFooter("Automatically ignores concealed and transient copies from password managers. Selecting an item pastes directly into the active app when Accessibility is granted.")
            }

            Section {
                if clipboard.entries.isEmpty {
                    Text("No clipboard entries yet. Copy any text or link and it will appear here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(clipboard.entries.prefix(15)) { entry in
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: entry.isPinned ? "pin.fill" : (entry.isURL ? "link" : "doc.text"))
                                .font(.system(size: 12))
                                .foregroundStyle(entry.isPinned ? .teal : .secondary)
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
                Text("Recent & Pinned Entries")
            }
        }
    }

    private var statusTitle: String {
        if isPaused { return "Clipboard history is paused" }
        if !clipboard.isEnabled { return "Clipboard history is off" }
        if clipboard.isHotkeyRegistered { return "Listening for \(clipboard.shortcut.displaySymbol)" }
        return "Shortcut unavailable (\(clipboard.shortcut.displaySymbol))"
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
