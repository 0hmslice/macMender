import Combine
import AppKit
import Foundation

/// The Wi-Fi, sound, and battery state behind macMender's own menu bar icons.
///
/// It waits for macOS to announce changes rather than polling, and only listens to the statuses
/// that are being shown.
@MainActor
final class SystemStatusMonitor: ObservableObject {
    @Published private(set) var wifi: WiFiStatus = .unavailable
    @Published private(set) var wifiDetails = WiFiDetails()
    @Published private(set) var sound = SoundStatus()
    @Published private(set) var battery: BatteryStatus?
    @Published private(set) var batteryDetails: BatteryDetails?

    private var wifiRefresh: Task<Void, Never>?
    private var wakeObserver: AnyCancellable?
    private let wifiReader = WiFiReader()
    private let soundReader = SoundReader()
    private let batteryReader = BatteryReader()
    private var activeModules: Set<StatusModule> = []
    /// Set while the control panel is open, so the details follow the connection.
    var isShowingWiFiDetails = false {
        didSet { if isShowingWiFiDetails, !oldValue { refreshWiFi() } }
    }
    private var powerModeObserver: AnyCancellable?

    init() {
        wifiReader.onChange = { [weak self] in self?.refreshWiFi() }
        soundReader.onChange = { [weak self] in self?.refreshSound() }
        batteryReader.onChange = { [weak self] in self?.refreshBattery() }
    }

    func monitor(_ modules: Set<StatusModule>) {
        for module in modules.subtracting(activeModules) { start(module) }
        for module in activeModules.subtracting(modules) { stop(module) }
        activeModules = modules
    }

    func setWiFiEnabled(_ isOn: Bool) {
        Task {
            try? await wifiReader.setPower(isOn)
            // Read back instead of assuming, in case macOS refused.
            refreshWiFi()
        }
    }

    func setVolume(_ volume: Double) {
        soundReader.setVolume(volume)
        refreshSound()
    }

    func toggleMute() {
        soundReader.setMuted(!sound.isMuted)
        refreshSound()
    }

    func selectOutput(_ id: UInt32) {
        soundReader.selectOutput(id)
        refreshSound()
    }

    func loadBatteryDetails() async {
        if let details = await BatteryReader.readDetails() { batteryDetails = details }
    }

    func selectInput(_ id: UInt32) {
        soundReader.selectInput(id)
        refreshSound()
    }

    func toggleInputMute() {
        guard let isInputMuted = sound.isInputMuted else { return }
        soundReader.setInputMuted(!isInputMuted)
        refreshSound()
    }

    func loadWiFiDetails() async {
        wifiDetails = await wifiReader.readDetails()
    }

    var canAskForNetworkName: Bool { wifiReader.canAskForNetworkName }

    func askForNetworkName() { wifiReader.askForNetworkName() }

    private func start(_ module: StatusModule) {
        switch module {
        case .wifi:
            wifiReader.start()
            wakeObserver = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
                .receive(on: RunLoop.main).sink { [weak self] _ in self?.refreshWiFi() }
            refreshWiFi()
        case .sound:
            soundReader.start()
            refreshSound()
        case .battery:
            batteryReader.start()
            powerModeObserver = NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.refreshBattery() }
            refreshBattery()
        }
    }

    private func stop(_ module: StatusModule) {
        switch module {
        case .wifi:
            wifiRefresh?.cancel()
            wakeObserver = nil
            wifiReader.stop()
        case .sound: soundReader.stop()
        case .battery:
            batteryReader.stop()
            powerModeObserver = nil
        }
    }

    private func refreshWiFi() {
        wifiRefresh?.cancel()
        wifiRefresh = Task {
            let status = await wifiReader.read()
            guard !Task.isCancelled else { return }
            if status != wifi { wifi = status }
            if isShowingWiFiDetails { await loadWiFiDetails() }
        }
    }

    private func refreshSound() {
        let status = soundReader.read()
        if status != sound { sound = status }
    }

    private func refreshBattery() {
        let status = batteryReader.read()
        if status != battery { battery = status }
    }
}
