import SwiftUI

/// Turns on macMender's compact Wi-Fi, sound, and battery icons and sets how close they sit.
struct StatusIconSettingsSection: View {
    @ObservedObject var appModel: AppModel

    private var settings: StatusIconSettings { appModel.store.config.appBehavior.statusIcons }

    var body: some View {
        Section {
            StatusIconPreview(settings: settings)
            SettingsToggle(
                "Compact status icons",
                detail: "Shows Wi-Fi, sound, and battery as one tidy group. Click them for a panel of controls, or scroll on the speaker to change the volume.",
                isOn: binding(\.isEnabled)
            )
            if settings.isEnabled {
                SettingsSlider(
                    title: "Space between icons",
                    value: Binding(get: { Double(settings.spacing) }, set: { update(\.spacing, to: Int($0)) }),
                    range: Double(StatusIconSettings.spacingRange.lowerBound)...Double(StatusIconSettings.spacingRange.upperBound),
                    step: 1,
                    valueLabel: "\(settings.spacing) pt",
                    minimumLabel: "Tight",
                    maximumLabel: "macOS"
                )
                SettingsToggle("Wi-Fi", isOn: binding(\.showsWiFi))
                SettingsToggle("Sound", isOn: binding(\.showsSound))
                SettingsToggle("Battery", isOn: binding(\.showsBattery))
                if settings.showsBattery {
                    Picker("Beside the battery", selection: Binding(get: { settings.batteryLabel }, set: { update(\.batteryLabel, to: $0) })) {
                        ForEach(BatteryLabel.allCases) { Text($0.title).tag($0) }
                    }
                }
                AppleIconsReminder(modules: settings.modules)
            }
        } header: {
            Text("Status Icons")
        } footer: {
            SettingsFooter("Choose what is in the panel with Edit Controls, at the bottom of it. Hold ⌘ and drag the icons to move them. If you turn this off, turn Apple's icons back on in System Settings › Menu Bar.")
        }
    }

    private func binding(_ keyPath: WritableKeyPath<StatusIconSettings, Bool>) -> Binding<Bool> {
        Binding(get: { settings[keyPath: keyPath] }, set: { update(keyPath, to: $0) })
    }

    private func update<Value>(_ keyPath: WritableKeyPath<StatusIconSettings, Value>, to value: Value) {
        var settings = settings
        settings[keyPath: keyPath] = value
        appModel.setStatusIcons(settings)
    }
}

/// Points out Apple's own icons while they repeat macMender's, since no app can hide them.
struct AppleIconsReminder: View {
    var modules: [StatusModule]
    @State private var lastCheck = Date()

    var body: some View {
        let visible = AppleMenuBarIcons.visible(among: modules)
        Group {
            if !visible.isEmpty {
                SettingsRow(
                    title: "Hide Apple’s \(visible.map(\.title).formatted(.list(type: .and)))",
                    detail: "Both sets are showing. Turn Apple’s off in System Settings to get the space back.",
                    systemImage: "menubar.rectangle",
                    tint: .blue
                ) {
                    Button("Open…") { NSWorkspace.shared.open(AppleMenuBarIcons.settingsURL) }
                        .accessibilityLabel("Open Menu Bar settings in System Settings")
                }
            }
        }
        // Coming back from System Settings is when this is most likely to have changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            lastCheck = Date()
        }
        .id(lastCheck)
    }
}

/// The real icons, drawn by the same code as the menu bar, beside Apple's spacing.
private struct StatusIconPreview: View {
    var settings: StatusIconSettings

    var body: some View {
        HStack(spacing: 24) {
            sample("macOS", spacing: StatusIconSettings.spacingRange.upperBound)
            Divider().frame(height: 34)
            sample("Compact", spacing: settings.spacing)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(.snappy(duration: 0.2), value: settings)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: \(settings.spacing) point spacing, compared with 16 points in macOS")
    }

    private func sample(_ title: String, spacing: Int) -> some View {
        VStack(spacing: 5) {
            Image(nsImage: StatusIconRenderer.image(for: content(spacing: spacing)))
                .renderingMode(.template)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 180)
    }

    private func content(spacing: Int) -> StatusIconContent {
        var settings = settings
        settings.spacing = spacing
        if settings.modules.isEmpty { settings.showsWiFi = true }
        return StatusIconContent(
            wifi: .connected(bars: 3),
            sound: SoundStatus(volume: 0.6),
            battery: BatteryStatus(percentage: 80, isCharging: false, isPluggedIn: false, minutesRemaining: 372, isLowPowerMode: false),
            settings: settings
        )
    }
}
