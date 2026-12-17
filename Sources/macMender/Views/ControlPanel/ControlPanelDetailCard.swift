import SwiftUI

/// A control opened in place, with everything there is to see and choose.
struct ControlPanelDetailCard: View {
    var control: ControlPanelControl
    @ObservedObject var monitor: SystemStatusMonitor
    @ObservedObject var controls: SystemControls
    @ObservedObject var mixer: AppVolumeMixer
    @ObservedObject var keepAwake: KeepAwakeService
    var back: () -> Void
    var open: (ControlPanelDestination) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            VStack(alignment: .leading, spacing: 10) {
                switch control {
                case .wifi: wifi
                case .bluetooth: bluetooth
                case .battery: battery
                case .keepAwake: awake
                case .sound: sound
                default: EmptyView()
                }
            }
            .padding(.horizontal, 6)
            Divider().padding(.horizontal, 6)
            settingsRow
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 28)
                    .background(.white.opacity(0.25), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(ControlPanelButtonStyle())
            .keyboardShortcut(.cancelAction)
            .help("Back")
            .accessibilityLabel("Back")

            Text(control.title).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            switch control {
            case .wifi:
                power("Wi-Fi", isOn: monitor.wifi.isPoweredOn, set: monitor.setWiFiEnabled)
            case .bluetooth where controls.canSwitchBluetooth:
                power("Bluetooth", isOn: controls.bluetooth?.isPoweredOn == true, set: controls.setBluetoothEnabled)
            case .battery:
                if let battery = monitor.battery {
                    Text("\(battery.percentage)%").monospacedDigit().controlPanelGlow(.secondaryText).padding(.trailing, 6)
                }
            default: EmptyView()
            }
        }
    }

    private func power(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: { set($0) }))
            .toggleStyle(.switch)
            .labelsHidden()
            .padding(.trailing, 6)
    }

    private var settingsRow: some View {
        ControlPanelRow(action: {
            switch control {
            case .wifi: open(.url(StatusModule.wifi.systemSettingsURL))
            case .bluetooth: open(.url(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!))
            case .battery: open(.url(StatusModule.battery.systemSettingsURL))
            case .sound: open(.url(StatusModule.sound.systemSettingsURL))
            default: open(.settings(.keepAwake))
            }
        }) {
            Text("\(control.title) Settings…")
        }
    }

    // MARK: Wi-Fi

    @ViewBuilder
    private var wifi: some View {
        if case .connected(let bars) = monitor.wifi {
            let details = monitor.wifiDetails
            ControlPanelDetailRow(
                symbolName: "wifi", symbolValue: Double(bars ?? 3) / 3, isOn: true,
                title: details.networkName ?? "Connected",
                detail: bars == nil ? "Wi-Fi connected" : bars == 3 ? "Strong signal" : bars == 2 ? "Good signal" : "Weak signal"
            )
            VStack(spacing: 6) {
                if let address = details.ipAddress { ControlPanelCopyRow(title: "IP Address", value: address) }
                if let channel = details.channel { ControlPanelFact("Channel", channel) }
                if let speed = details.linkSpeed { ControlPanelFact("Link Speed", speed) }
            }
            if details.networkName == nil, monitor.canAskForNetworkName {
                Button("Show Network Name…", action: monitor.askForNetworkName)
                    .controlSize(.small)
                    .help("macOS asks for Location access before it tells an app the network’s name")
            }
        } else {
            ControlPanelNote(monitor.wifi.summary)
        }
    }

    // MARK: Bluetooth

    @ViewBuilder
    private var bluetooth: some View {
        if let status = controls.bluetooth, status.isPoweredOn {
            if status.devices.isEmpty { ControlPanelNote("No devices are paired with this Mac.") }
            ControlPanelScroll {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(status.devices) { device in
                        Button { controls.toggleConnection(of: device) } label: {
                            ControlPanelDetailRow(
                                symbolName: device.symbolName, isOn: device.isConnected, title: device.name,
                                detail: controls.busyDevice == device.id
                                    ? device.isConnected ? "Disconnecting…" : "Connecting…"
                                    : device.isConnected ? "Connected" : nil,
                                value: device.batteryPercentage.map { "\($0)%" }
                            )
                        }
                        .buttonStyle(ControlPanelButtonStyle())
                        .allowsHitTesting(device.canConnect)
                        .accessibilityHint(device.canConnect ? device.isConnected ? "Disconnects" : "Connects" : "")
                    }
                }
            }
            .task { await controls.refreshBluetooth() }
        } else {
            ControlPanelNote("Bluetooth is off.")
        }
    }

    // MARK: Battery

    @ViewBuilder
    private var battery: some View {
        if let battery = monitor.battery {
            ControlPanelDetailRow(
                symbolName: battery.symbolName, isOn: battery.isCharging, tint: .green,
                title: powerSource(battery), detail: battery.shortDescription
            )
            if battery.isLowPowerMode {
                ControlPanelDetailRow(symbolName: "leaf.fill", isOn: true, tint: .yellow, title: "Low Power Mode", detail: "On")
            }
            VStack(spacing: 6) {
                if let capacity = monitor.batteryDetails?.maximumCapacity { ControlPanelFact("Maximum Capacity", capacity) }
                if let cycles = monitor.batteryDetails?.cycleCount { ControlPanelFact("Charge Cycles", cycles.formatted()) }
            }
            .task(id: battery.isPluggedIn) { await monitor.loadBatteryDetails() }
        }
    }

    private func powerSource(_ battery: BatteryStatus) -> String {
        guard battery.isPluggedIn else { return "Battery Power" }
        return monitor.batteryDetails?.adapterWatts.map { "\($0) W Power Adapter" } ?? "Power Adapter"
    }

    // MARK: Keep Awake

    @ViewBuilder
    private var awake: some View {
        ControlPanelNote(keepAwake.session.map {
            $0.endsAt.map { "Your Mac stays awake until \($0.formatted(date: .omitted, time: .shortened))." }
                ?? "Your Mac stays awake until you turn this off."
        } ?? "Your Mac sleeps as usual.")
        VStack(spacing: 0) {
            ForEach(KeepAwakeDuration.allCases) { duration in
                ControlPanelRow(action: { keepAwake.start(duration: duration, keepDisplayAwake: false) }) {
                    Text(duration.title)
                }
            }
            if keepAwake.isActive {
                ControlPanelRow(action: keepAwake.stop) { Text("Turn Off") }
            }
        }
        .padding(.horizontal, -6)
    }

    // MARK: Sound

    @ViewBuilder
    private var sound: some View {
        if let volume = monitor.sound.volume {
            ControlPanelLevel(
                title: "Volume", value: Binding(get: { monitor.sound.isMuted ? 0 : volume }, set: { monitor.setVolume($0) }),
                minimumSymbol: monitor.sound.isSilent ? "speaker.slash.fill" : "speaker.fill", maximumSymbol: "speaker.wave.3.fill",
                minimumAction: .init(title: monitor.sound.isMuted ? "Unmute" : "Mute", perform: monitor.toggleMute)
            )
        }
        ControlPanelScroll {
            VStack(alignment: .leading, spacing: 12) {
                if AppVolumeMixer.isSupported { apps }
                devices("Output", monitor.sound.outputs, selected: monitor.sound.currentOutputID, select: monitor.selectOutput)
                devices("Input", monitor.sound.inputs, selected: monitor.sound.currentInputID, select: monitor.selectInput)
            }
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 8) {
            ControlPanelHeading("Apps")
            if mixer.apps.isEmpty {
                ControlPanelNote("Apps appear here while they play sound.")
            } else if mixer.permission == .granted {
                ForEach(mixer.apps) { app in
                    ControlPanelAppVolume(app: app) { mixer.setVolume($0, for: app.id) }
                }
            } else {
                ControlPanelNote("Set a volume for each app. macOS calls this System Audio Recording, but nothing is recorded or leaves your Mac.")
                Button(mixer.permission == .denied ? "Open Privacy Settings…" : "Allow…", action: mixer.askForPermission)
                    .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private func devices(
        _ title: String, _ devices: [SoundStatus.Device], selected: UInt32?, select: @escaping (UInt32) -> Void
    ) -> some View {
        if !devices.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ControlPanelHeading(title)
                ForEach(devices) { device in
                    Button { select(device.id) } label: {
                        ControlPanelDetailRow(symbolName: device.symbolName, isOn: device.id == selected, title: device.name)
                    }
                    .buttonStyle(ControlPanelButtonStyle())
                    .accessibilityAddTraits(device.id == selected ? .isSelected : [])
                }
            }
        }
    }
}

/// Scrolls only when there is more than fits.
private struct ControlPanelScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }
}

private struct ControlPanelHeading: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .controlPanelGlow(.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One app's volume, relative to the Mac's. Its icon mutes it.
struct ControlPanelAppVolume: View {
    var app: AppVolume
    var setVolume: (Double) -> Void
    /// Where the slider returns to when the app is unmuted.
    @State private var volumeBeforeMuting = 1.0

    var body: some View {
        HStack(spacing: 10) {
            Button {
                if app.volume > 0 { volumeBeforeMuting = app.volume }
                setVolume(app.volume > 0 ? 0 : volumeBeforeMuting)
            } label: {
                Group {
                    if let icon = app.icon { Image(nsImage: icon).resizable() } else { Image(systemName: "app.fill").resizable() }
                }
                .frame(width: 30, height: 30)
                .saturation(app.volume > 0 ? 1 : 0)
                .opacity(app.volume > 0 ? 1 : 0.5)
                .contentShape(.rect)
            }
            .buttonStyle(ControlPanelButtonStyle())
            .help(app.volume > 0 ? "Mute \(app.name)" : "Unmute \(app.name)")
            .accessibilityLabel(app.volume > 0 ? "Mute \(app.name)" : "Unmute \(app.name)")

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(app.name).lineLimit(1)
                    Spacer()
                    Text(app.volume > 0 ? app.volume.formatted(.percent.precision(.fractionLength(0))) : "Muted")
                        .monospacedDigit()
                        .controlPanelGlow(.secondaryText)
                }
                .font(.system(size: 12))
                ControlPanelTrack(title: "\(app.name) volume", value: Binding(get: { app.volume }, set: { setVolume($0) }))
            }
        }
    }
}

private struct ControlPanelNote: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .controlPanelGlow(.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ControlPanelDetailRow: View {
    var symbolName: String
    var symbolValue: Double = 1
    var isOn: Bool
    var tint: Color = .accentColor
    var title: String
    var detail: String?
    var value: String?

    var body: some View {
        HStack(spacing: 10) {
            ControlPanelDisc(symbolName: symbolName, symbolValue: symbolValue, isOn: isOn, tint: tint, diameter: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13)).lineLimit(1)
                if let detail {
                    Text(detail).font(.system(size: 11)).controlPanelGlow(.secondaryText)
                }
            }
            Spacer(minLength: 0)
            if let value {
                Text(value).font(.system(size: 12)).monospacedDigit().controlPanelGlow(.secondaryText)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct ControlPanelFact: View {
    var title: String
    var value: String

    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().controlPanelGlow(.secondaryText)
        }
        .font(.system(size: 12))
        .accessibilityElement(children: .combine)
    }
}

/// A value that copies itself when clicked, and says so.
private struct ControlPanelCopyRow: View {
    var title: String
    var value: String
    @State private var didCopy = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
                didCopy = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: didCopy ? "checkmark" : "doc.on.doc").imageScale(.small)
                    Text(value).monospacedDigit()
                }
                .controlPanelGlow(.secondaryText)
                .contentShape(.rect)
            }
            .buttonStyle(ControlPanelButtonStyle())
            .help("Copy")
            .accessibilityLabel(didCopy ? "\(value), copied" : "Copy \(value)")
        }
        .font(.system(size: 12))
    }
}

/// A full-width row that lights up under the pointer, like a menu item.
private struct ControlPanelRow<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background {
                    if isHovered { RoundedRectangle(cornerRadius: 14, style: .continuous).controlPanelGlow(.track) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .onHover { isHovered = $0 }
    }
}
