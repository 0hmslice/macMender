import AppKit
import Carbon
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

                SettingsRow(
                    title: "Launcher Shortcut",
                    detail: "Click to record any modifier + key combination."
                ) {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { launcher.launcherShortcut },
                            set: { launcher.launcherShortcut = $0 }
                        ),
                        defaultShortcut: .defaultLauncher,
                        isDisabled: !launcher.isEnabled
                    )
                }
            } header: {
                Text("Launcher Activation")
            } footer: {
                SettingsFooter("Click any shortcut box and press a modifier + key combination. Press Escape to cancel.")
            }

            Section {
                SettingsRow(
                    title: "Step 1: Free up ⌘ Space in macOS",
                    detail: "Open Keyboard Settings → Keyboard Shortcuts → Spotlight, then uncheck \"Show Spotlight search\" (or remap it).",
                    systemImage: "keyboard",
                    tint: .blue
                ) {
                    Button("Open Keyboard Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }

                SettingsRow(
                    title: "Step 2: Bind macMender to ⌘ Space",
                    detail: spotlightSwitchDetail,
                    systemImage: "command",
                    tint: .mint
                ) {
                    if isUsingCommandSpace && launcher.isHotkeyRegistered {
                        SettingsStatusBadge(title: "Active on ⌘ Space", tone: .active)
                    } else {
                        Button(isUsingCommandSpace ? "Retry ⌘ Space" : "Use ⌘ Space") {
                            launcher.isEnabled = true
                            launcher.launcherShortcut = Self.commandSpaceHotkey
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } header: {
                Text("Replace Spotlight (⌘ Space)")
            } footer: {
                SettingsFooter("If another launcher (like Raycast or Alfred) currently owns ⌘ Space, change its shortcut first, then click Use ⌘ Space.")
            }

            Section {
                SettingsToggle(
                    "Direct window snap hotkeys",
                    detail: "Snap the active window (including macMender's own window) instantly without opening the launcher.",
                    isOn: Binding(
                        get: { launcher.directSnapHotkeysEnabled },
                        set: { launcher.directSnapHotkeysEnabled = $0 }
                    )
                )

                SettingsRow(title: "Snap Left Half") {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { launcher.snapLeftShortcut },
                            set: { launcher.snapLeftShortcut = $0 }
                        ),
                        defaultShortcut: .defaultSnapLeft,
                        isDisabled: !launcher.directSnapHotkeysEnabled
                    )
                }

                SettingsRow(title: "Snap Right Half") {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { launcher.snapRightShortcut },
                            set: { launcher.snapRightShortcut = $0 }
                        ),
                        defaultShortcut: .defaultSnapRight,
                        isDisabled: !launcher.directSnapHotkeysEnabled
                    )
                }

                SettingsRow(title: "Maximize Window") {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { launcher.snapMaximizeShortcut },
                            set: { launcher.snapMaximizeShortcut = $0 }
                        ),
                        defaultShortcut: .defaultSnapMaximize,
                        isDisabled: !launcher.directSnapHotkeysEnabled
                    )
                }

                SettingsRow(title: "Restore or Center Window") {
                    ShortcutRecorderButton(
                        shortcut: Binding(
                            get: { launcher.snapRestoreShortcut },
                            set: { launcher.snapRestoreShortcut = $0 }
                        ),
                        defaultShortcut: .defaultSnapRestore,
                        isDisabled: !launcher.directSnapHotkeysEnabled
                    )
                }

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
                    detail: "Required to resize and position other apps' windows without stealing focus.",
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

    private static let commandSpaceHotkey = CustomHotkey(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(cmdKey))

    private var isUsingCommandSpace: Bool {
        launcher.launcherShortcut == Self.commandSpaceHotkey
    }

    private var spotlightSwitchDetail: String {
        if isUsingCommandSpace && launcher.isHotkeyRegistered {
            return "macMender is active on ⌘ Space."
        }
        if isUsingCommandSpace && !launcher.isHotkeyRegistered {
            return "⌘ Space is still reserved by Spotlight or another app. Free it in Keyboard Settings, then click Retry."
        }
        return "Switch macMender's launcher shortcut to ⌘ Space once Spotlight is disabled."
    }

    private var statusTitle: String {
        if isPaused { return "Launcher is paused" }
        if !launcher.isEnabled { return "Launcher shortcut is off" }
        if launcher.isHotkeyRegistered { return "Listening for \(launcher.launcherShortcut.displaySymbol)" }
        return "Shortcut unavailable (\(launcher.launcherShortcut.displaySymbol))"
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
