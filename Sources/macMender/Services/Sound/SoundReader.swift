import CoreAudio
import Foundation

/// Reads and changes the Mac's sound output and input, and reports changes made anywhere else.
@MainActor
final class SoundReader {
    var onChange: (() -> Void)?

    private var systemListeners: [AudioObjectListener] = []
    private var deviceListeners: [AudioObjectListener] = []
    private var listenedDevices: [AudioObjectID?] = []

    func start() {
        guard systemListeners.isEmpty else { return }
        systemListeners = [.defaultOutput, .defaultInput, .devices].compactMap { listen(to: .system, $0) }
        followCurrentDevices()
    }

    func stop() {
        (systemListeners + deviceListeners).forEach { $0.stop() }
        systemListeners = []
        deviceListeners = []
        listenedDevices = []
    }

    func read() -> SoundStatus {
        let output = AudioObjectID.defaultOutput
        let input = AudioObjectID.defaultInput
        let devices = AudioObjectID.system.objects(.devices)
        return SoundStatus(
            volume: output?.value(.volume, as: Float32.self).map(Double.init),
            isMuted: output?.flag(.outputMute) == true,
            outputs: describe(devices, for: kAudioObjectPropertyScopeOutput),
            currentOutputID: output,
            inputs: describe(devices, for: kAudioObjectPropertyScopeInput),
            currentInputID: input,
            isInputMuted: input?.flag(.inputMute)
        )
    }

    func setVolume(_ volume: Double) {
        guard let device = AudioObjectID.defaultOutput else { return }
        // Moving the slider should be heard, as it is with the volume keys.
        if volume > 0 { device.set(UInt32(0), for: .outputMute) }
        device.set(Float32(min(1, max(0, volume))), for: .volume)
    }

    func setMuted(_ isMuted: Bool) { AudioObjectID.defaultOutput?.set(UInt32(isMuted ? 1 : 0), for: .outputMute) }
    func setInputMuted(_ isMuted: Bool) { AudioObjectID.defaultInput?.set(UInt32(isMuted ? 1 : 0), for: .inputMute) }
    func selectOutput(_ id: UInt32) { AudioObjectID.system.set(id, for: .defaultOutput) }
    func selectInput(_ id: UInt32) { AudioObjectID.system.set(id, for: .defaultInput) }

    // MARK: Listening

    private func followCurrentDevices() {
        let output = AudioObjectID.defaultOutput
        let input = AudioObjectID.defaultInput
        guard [output, input] != listenedDevices else { return }
        deviceListeners.forEach { $0.stop() }
        deviceListeners = [(output, .volume), (output, .outputMute), (input, .inputMute)].compactMap { device, address in
            device.flatMap { listen(to: $0, address) }
        }
        listenedDevices = [output, input]
    }

    private func listen(to object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> AudioObjectListener? {
        AudioObjectListener(object, address) { [weak self] in
            self?.followCurrentDevices()
            self?.onChange?()
        }
    }

    // MARK: Devices

    private func describe(_ devices: [AudioObjectID], for scope: AudioObjectPropertyScope) -> [SoundStatus.Device] {
        devices.filter { isSelectable($0, for: scope) }.compactMap { device in
            device.string(.name).map { .init(id: device, name: $0, symbolName: symbolName(for: device, named: $0)) }
        }
    }

    private func isSelectable(_ device: AudioObjectID, for scope: AudioObjectPropertyScope) -> Bool {
        // Hidden devices and ones that cannot be the default do not belong in the list.
        device.flag(.init(kAudioDevicePropertyIsHidden)) != true &&
            device.flag(.init(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope)) == true
    }

    private func symbolName(for device: AudioObjectID, named name: String) -> String {
        switch device.value(.init(kAudioDevicePropertyTransportType), as: UInt32.self) {
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
        case kAudioDeviceTransportTypeAirPlay: "airplayaudio"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: AudioSymbol.airPods(named: name) ?? "headphones"
        default: "hifispeaker.fill"
        }
    }
}
