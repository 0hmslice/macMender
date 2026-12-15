import SwiftUI

struct LauncherSettingsView: View {
    @ObservedObject var appModel: AppModel

    private var launcher: LauncherService { appModel.launcher }
    private var isPaused: Bool { appModel.store.config.safeModeEnabled }

    var body: some View {
        SettingsPage(section: .launcher) {
            Section {
                SettingsRow(
                    title: statusTitle,
                    detail: "\(launcher.appCatalog.apps.count) applications indexed · \(WindowSnapAction.allCases.count) window snap commands",
                    systemImage: SettingsSection.launcher.symbolName,
                    tint: SettingsSection.launcher.tint
                ) {
                    SettingsStatusBadge(title: badgeTitle, tone: statusTone)
                    Button("Open Launcher") {
                        launcher.show()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isPaused)
                }
            }

            Section {
                SettingsToggle(
                    "Enable global launcher shortcut",
                    detail: "Uses Carbon's RegisterEventHotKey so it works globally without triggering Input Monitoring prompts.",
                    isOn: Binding(
                        get: { launcher.isEnabled },
                        set: { launcher.isEnabled = $0 }
                    )
                )

                Picker("Shortcut", selection: Binding(
                    get: { launcher.shortcutPreset },
                    set: { launcher.shortcutPreset = $0 }
                )) {
                    ForEach(LauncherShortcutPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .disabled(!launcher.isEnabled)
            } header: {
                Text("Launcher Activation")
            } footer: {
                SettingsFooter("If you choose Command + Space, disable or remap Spotlight's shortcut in System Settings → Keyboard → Keyboard Shortcuts → Spotlight.")
            }

            Section {
                SettingsToggle(
                    "Direct window snap hotkeys",
                    detail: "⌃⌥ ← Left Half · ⌃⌥ → Right Half · ⌃⌥ ↑ Maximize · ⌃⌥ ↓ Restore or Center.",
                    isOn: Binding(
                        get: { launcher.directSnapHotkeysEnabled },
                        set: { launcher.directSnapHotkeysEnabled = $0 }
                    )
                )

                SettingsToggle(
                    "Windows-style Snap Assist",
                    detail: "After snapping to the left or right half, show open windows on the opposite side so you can pick a split partner in one click or keypress.",
                    isOn: Binding(
                        get: { launcher.snapAssistEnabled },
                        set: { launcher.snapAssistEnabled = $0 }
                    )
                )
            } header: {
                Text("Window Snapping & Snap Assist")
            } footer: {
                SettingsFooter("Snap Assist discards window thumbnails as soon as it closes so idle memory stays near zero.")
            }

            Section {
                PermissionSettingsRow(
                    title: "Accessibility",
                    detail: "Required to resize and position the frontmost app's window without stealing focus.",
                    systemImage: "hand.raised.fill",
                    tint: .green,
                    state: appModel.permissions.accessibility,
                    request: { appModel.permissions.requestAccessibility() },
                    openSettings: { appModel.permissions.openAccessibilitySettings() }
                )
            } header: {
                Text("Permissions")
            }

            Section {
                SettingsRow(
                    title: "Installed Applications",
                    detail: "Scans /Applications, /System/Applications, CoreServices, Cryptexes, and ~/Applications.",
                    systemImage: "square.grid.2x2.fill",
                    tint: .blue
                ) {
                    Button(launcher.appCatalog.isScanning ? "Scanning…" : "Rescan Apps") {
                        launcher.rescanApps()
                    }
                    .disabled(launcher.appCatalog.isScanning)
                }
            } header: {
                Text("App Search")
            } footer: {
                SettingsFooter("Supports fuzzy matching, initials (e.g. \"vsc\" or \"am\"), running-app prioritization, usage ranking, and inline math.")
            }

            Section {
                ForEach(WindowSnapAction.allCases) { action in
                    SettingsRow(
                        title: action.title,
                        detail: action.subtitle,
                        systemImage: action.symbolName,
                        tint: .accentColor
                    ) {
                        EmptyView()
                    }
                }
            } header: {
                Text("Window Snapping Commands")
            }
        }
    }

    private var statusTitle: String {
        if isPaused { return "Launcher is paused" }
        if !launcher.isEnabled { return "Launcher shortcut is off" }
        if launcher.isHotkeyRegistered { return "Listening for \(launcher.shortcutPreset.displaySymbol)" }
        return "Shortcut unavailable (\(launcher.shortcutPreset.displaySymbol))"
    }

    private var badgeTitle: String {
        if isPaused { return "Paused" }
        if !launcher.isEnabled { return "Off" }
        return launcher.isHotkeyRegistered ? "Active" : "Conflict"
    }

    private var statusTone: MacMenderStatusTone {
        if isPaused { return .paused }
        if !launcher.isEnabled { return .neutral }
        return launcher.isHotkeyRegistered ? .active : .attention
    }
}
