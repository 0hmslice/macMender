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
                    detail: "\(launcher.appCatalog.apps.count) apps ready to search",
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
                    "Enable the launcher shortcut",
                    detail: "Opens the launcher from any app.",
                    isOn: Binding(
                        get: { launcher.isEnabled },
                        set: { launcher.isEnabled = $0 }
                    )
                )

                SettingsRow(
                    title: "Shortcut",
                    detail: "Click, then press the keys you want. Escape cancels."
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
                Text("Launcher")
            } footer: {
                SettingsFooter("Type part of a name or its initials. Sums, web addresses, and window commands work too.")
            }

            Section {
                SettingsRow(
                    title: "1. Free up ⌘ Space",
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
                    title: "2. Give it to macMender",
                    detail: spotlightSwitchDetail,
                    systemImage: "command",
                    tint: SettingsSection.launcher.tint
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
                    "Snap windows with the keyboard",
                    detail: "Arrange the window in front without opening the launcher.",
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
                    "Snap Assist",
                    detail: "After you snap a window to one half, choose another to fill the other half.",
                    isOn: Binding(
                        get: { launcher.snapAssistEnabled },
                        set: { launcher.snapAssistEnabled = $0 }
                    )
                )
            } header: {
                Text("Window Snapping")
            } footer: {
                SettingsFooter("The launcher also has top and bottom halves, quarters, and center. These shortcuts turn off while VoiceOver is on, because it uses the same keys.")
            }

            Section {
                PermissionSettingsRow(
                    title: AppIdentity.accessibilityPermissionTitle,
                    detail: "Needed to move and resize other apps' windows.",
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
                    detail: "Searches the Applications folders. Scan again after installing something new.",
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
            return "Spotlight still uses ⌘ Space. Turn that off in Keyboard Settings, then click Retry."
        }
        return "Switch macMender's launcher shortcut to ⌘ Space once Spotlight is disabled."
    }

    private var statusTitle: String {
        if isPaused { return "Launcher is paused" }
        if !launcher.isEnabled { return "Launcher shortcut is off" }
        if launcher.isHotkeyRegistered { return "Listening for \(launcher.launcherShortcut.displaySymbol)" }
        return "macOS already uses \(launcher.launcherShortcut.displaySymbol)"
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
