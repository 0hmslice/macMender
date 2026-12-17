import SwiftUI

/// The panel under macMender's status icons, laid out like Control Center: separate glass controls
/// that switch something when clicked, or open in place to show more.
struct ControlPanelView: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var monitor: SystemStatusMonitor
    @ObservedObject var controls: SystemControls
    @ObservedObject var mixer: AppVolumeMixer
    @State var isEditing = false
    var open: (ControlPanelDestination) -> Void

    @State private var expanded: ControlPanelControl?
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var items: [ControlPanelItem] { appModel.store.config.appBehavior.statusIcons.controls }

    var body: some View {
        Group {
            if isEditing {
                ControlPanelEditor(
                    items: Binding(get: { items }, set: { save($0) }),
                    available: ControlPanelControl.allCases.filter(isAvailable),
                    glass: glass, done: { animate { isEditing = false } }
                ) { item in
                    AnyView(view(for: item))
                }
            } else if let expanded {
                ControlPanelDetailCard(
                    control: expanded, monitor: monitor, controls: controls, mixer: mixer, keepAwake: appModel.keepAwake,
                    back: { animate { self.expanded = nil } }, open: open
                )
                .controlPanelGlass(radius: 28, id: expanded.rawValue, in: glass)
            } else {
                grid
            }
        }
        .frame(width: ControlPanelLayout.width, alignment: .top)
        // Clicks between the controls belong to the panel, not to the window behind it.
        .background(Color.black.opacity(0.01))
        // The glass is dark in light mode too, so everything on it stays white.
        .environment(\.colorScheme, .dark)
        .environment(\.controlPanelTint, appModel.store.config.appBehavior.glassTint ?? 0)
        .task { await controls.follow() }
    }

    private var grid: some View {
        let tiles = ControlPanelGrid(items: items.filter { isAvailable($0.control) }) { item in
            view(for: item)
                .controlPanelGlass(radius: item.radius, id: item.control.rawValue, in: glass)
                .contextMenu { menu(for: item) }
        }
        return VStack(spacing: 16) {
            tiles
            ControlPanelPill("Edit Controls") { animate { isEditing = true } }
                .controlPanelGlass(radius: ControlPanelPill.height / 2, id: "edit", in: glass)
                .modifier(ControlPanelRowEntrance(row: tiles.layout.rowCount))
        }
    }

    private func animate(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.32), change)
    }

    private func save(_ items: [ControlPanelItem]) {
        var settings = appModel.store.config.appBehavior.statusIcons
        settings.controls = items
        appModel.setStatusIcons(settings)
    }

    @ViewBuilder
    private func menu(for item: ControlPanelItem) -> some View {
        if state(for: item.control).showsDetails {
            Button("Show Details") { animate { expanded = item.control } }
            Divider()
        }
        Button("Edit Controls…") { animate { isEditing = true } }
    }

    // MARK: Controls

    /// A control this Mac cannot offer, such as a battery on a desktop, is left out.
    private func isAvailable(_ control: ControlPanelControl) -> Bool {
        switch control {
        case .wifi: monitor.wifi != .unavailable
        case .battery: monitor.battery != nil
        case .display: controls.brightness != nil
        case .darkMode: controls.isDarkMode != nil
        case .nightShift: controls.isNightShiftOn != nil
        case .lockScreen: PrivateWindowAPI.canLockScreen
        default: true
        }
    }

    @ViewBuilder
    private func view(for item: ControlPanelItem) -> some View {
        switch item.control {
        case .display:
            ControlPanelSlider(
                title: item.control.title,
                value: Binding(get: { controls.brightness ?? 0 }, set: { controls.setBrightness($0) }),
                minimumSymbol: "sun.min.fill", maximumSymbol: "sun.max.fill"
            )
        case .sound:
            ControlPanelSlider(
                title: item.control.title,
                value: monitor.sound.volume.map { volume in
                    Binding(get: { monitor.sound.isMuted ? 0 : volume }, set: { monitor.setVolume($0) })
                },
                unavailableText: "Set the volume on \(monitor.sound.currentOutput?.name ?? "this device")",
                minimumSymbol: monitor.sound.isSilent ? "speaker.slash.fill" : "speaker.fill",
                maximumSymbol: "speaker.wave.3.fill",
                minimumAction: .init(title: monitor.sound.isMuted ? "Unmute" : "Mute", perform: monitor.toggleMute),
                accessory: .init(
                    title: "App volumes, output, and input", symbolName: "airplay.audio",
                    perform: { animate { expanded = .sound } }
                )
            )
        default:
            let state = state(for: item.control)
            if item.isWide {
                ControlPanelTile(state: state) { animate { expanded = item.control } }
            } else {
                ControlPanelButton(state: state) { animate { expanded = item.control } }
            }
        }
    }

    private func state(for control: ControlPanelControl) -> ControlPanelState {
        var state = ControlPanelState(title: control.title)
        switch control {
        case .wifi:
            state.symbolName = monitor.wifi.isPoweredOn ? "wifi" : "wifi.slash"
            state.symbolValue = monitor.wifi.strength
            state.isOn = monitor.wifi.isPoweredOn
            state.subtitle = switch monitor.wifi {
            case .connected: monitor.wifiDetails.networkName ?? "Connected"
            case .notConnected: "Not Connected"
            case .off, .unavailable: "Off"
            }
            state.action = { monitor.setWiFiEnabled(!monitor.wifi.isPoweredOn) }
            state.showsDetails = true
        case .bluetooth:
            let isOn = controls.bluetooth?.isPoweredOn == true
            state.symbolName = ControlPanelIcon.bluetooth
            state.isOn = isOn
            state.subtitle = controls.bluetooth?.summary ?? "Checking…"
            if controls.canSwitchBluetooth, controls.bluetooth != nil { state.action = { controls.setBluetoothEnabled(!isOn) } }
            state.showsDetails = true
        case .battery:
            guard let battery = monitor.battery else { break }
            state.symbolName = battery.symbolName
            state.headline = "\(battery.percentage)%"
            state.subtitle = battery.shortDescription
            state.isOn = battery.isCharging || battery.isLowPowerMode
            state.tint = battery.isLowPowerMode ? .yellow : .green
            state.showsDetails = true
        case .keepAwake:
            let keepAwake = appModel.keepAwake
            state.symbolName = keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
            state.isOn = keepAwake.isActive
            state.subtitle = keepAwake.session?.shortDescription ?? "Off"
            state.tint = SettingsSection.keepAwake.tint
            state.action = {
                if keepAwake.isActive { keepAwake.stop() } else { keepAwake.start(duration: .untilStopped, keepDisplayAwake: false) }
            }
            state.showsDetails = true
        case .darkMode:
            state.toggles("circle.lefthalf.filled", isOn: controls.isDarkMode == true, tint: .black, controls.toggleDarkMode)
        case .nightShift:
            state.toggles("sun.horizon.fill", isOn: controls.isNightShiftOn == true, tint: .orange, controls.toggleNightShift)
        case .microphone:
            let isMuted = monitor.sound.isInputMuted
            let name = monitor.sound.currentInput?.name ?? "The microphone"
            state.toggles(isMuted == true ? "mic.slash.fill" : "mic.fill", isOn: isMuted == true, tint: .red, monitor.toggleInputMute)
            state.subtitle = isMuted.map { $0 ? "Muted" : "On" } ?? "Can’t Mute"
            state.isEnabled = isMuted != nil
            state.help = isMuted.map { $0 ? "Unmute \(name)" : "Mute \(name)" } ?? "\(name) can’t be muted"
        case .screenshot:
            state.opens("camera.viewfinder", subtitle: appModel.capture.enabled ? appModel.capture.shortcut.displaySymbol : "⇧⌘5") { open(.screenshot) }
        case .lockScreen:
            state.opens("lock.fill", subtitle: "⌃⌘Q") { open(.lockScreen) }
        case .launcher:
            state.opens(SettingsSection.launcher.symbolName, subtitle: appModel.launcher.launcherShortcut.displaySymbol) { open(.launcher) }
        case .clipboard:
            state.opens(SettingsSection.clipboard.symbolName, subtitle: appModel.clipboard.isEnabled ? appModel.clipboard.shortcut.displaySymbol : "Turn On…") {
                open(appModel.clipboard.isEnabled ? .clipboard : .settings(.clipboard))
            }
        case .dockPreviews:
            let isOn = appModel.activeProfile.dockPreviews.enabled
            state.toggles(SettingsSection.dockPreviews.symbolName, isOn: isOn) { appModel.setDockPreviewsEnabled(!isOn) }
        case .windowSwitcher:
            let isOn = appModel.activeProfile.windowSwitcher.enabled
            state.toggles(SettingsSection.windowSwitcher.symbolName, isOn: isOn) { appModel.setWindowSwitcherEnabled(!isOn) }
        case .display, .sound:
            break
        }
        return state
    }
}

/// What a round or capsule control shows and does right now.
struct ControlPanelState {
    var title: String
    /// Shown instead of the title, as with the battery's percentage.
    var headline: String?
    var subtitle = ""
    var symbolName = ""
    var symbolValue: Double = 1
    var isOn = false
    var isEnabled = true
    var tint: Color = .accentColor
    var help: String?
    /// `nil` when there is nothing to switch, so a click shows the details.
    var action: (() -> Void)?
    var showsDetails = false

    var spokenValue: String { headline.map { "\($0), \(subtitle)" } ?? subtitle }

    mutating func toggles(_ symbolName: String, isOn: Bool, tint: Color = .accentColor, _ action: @escaping () -> Void) {
        self.symbolName = symbolName
        self.isOn = isOn
        self.tint = tint
        self.action = action
        subtitle = isOn ? "On" : "Off"
    }

    mutating func opens(_ symbolName: String, subtitle: String, _ action: @escaping () -> Void) {
        self.symbolName = symbolName
        self.subtitle = subtitle
        self.action = action
    }
}

/// Places the panel leads to, each of which closes it.
enum ControlPanelDestination {
    case url(URL)
    case screenshot
    case lockScreen
    case launcher
    case clipboard
    case settings(SettingsSection)
}

extension ControlPanelItem {
    var radius: CGFloat { control.isSlider ? 26 : ControlPanelLayout.cell / 2 }
}

private extension WiFiStatus {
    var strength: Double {
        if case .connected(let bars) = self { Double(bars ?? 3) / 3 } else { 1 }
    }
}

private extension KeepAwakeSession {
    var shortDescription: String {
        endsAt.map { "Until \($0.formatted(date: .omitted, time: .shortened))" } ?? "On"
    }
}

extension BatteryStatus {
    var symbolName: String {
        if isCharging { return "battery.100percent.bolt" }
        return switch percentage {
        case 88...: "battery.100percent"
        case 63..<88: "battery.75percent"
        case 38..<63: "battery.50percent"
        case 13..<38: "battery.25percent"
        default: "battery.0percent"
        }
    }

    /// Fits under the percentage: "2 hr, 10 min left", "Charging", or "Fully Charged".
    var shortDescription: String {
        if let timeDescription { return timeDescription }
        if isCharging { return "Charging" }
        if isPluggedIn { return percentage >= 100 ? "Fully Charged" : "Plugged In" }
        return isLowPowerMode ? "Low Power Mode" : "On Battery"
    }
}
