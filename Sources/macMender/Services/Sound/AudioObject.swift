import AudioToolbox
import CoreAudio
import Foundation

/// The small part of Core Audio's property API that macMender uses.
extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static var defaultOutput: AudioObjectID? { system.object(.defaultOutput) }
    static var defaultInput: AudioObjectID? { system.object(.defaultInput) }

    func value<Value: BitwiseCopyable & ExpressibleByIntegerLiteral>(_ address: AudioObjectPropertyAddress, as type: Value.Type = Value.self) -> Value? {
        var address = address
        guard AudioObjectHasProperty(self, &address) else { return nil }
        var value: Value = 0
        var size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(self, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    /// A flag, or `nil` when this object does not have it.
    func flag(_ address: AudioObjectPropertyAddress) -> Bool? {
        value(address, as: UInt32.self).map { $0 != 0 }
    }

    func object(_ address: AudioObjectPropertyAddress) -> AudioObjectID? {
        value(address, as: AudioObjectID.self).flatMap { $0 == kAudioObjectUnknown ? nil : $0 }
    }

    func objects(_ address: AudioObjectPropertyAddress) -> [AudioObjectID] {
        var address = address
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(self, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(self, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    func string(_ address: AudioObjectPropertyAddress) -> String? {
        var address = address
        var string: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(self, &address, 0, nil, &size, &string) == noErr else { return nil }
        return string?.takeRetainedValue() as String?
    }

    func set<Value: BitwiseCopyable>(_ value: Value, for address: AudioObjectPropertyAddress) {
        var address = address
        var value = value
        guard AudioObjectHasProperty(self, &address) else { return }
        AudioObjectSetPropertyData(self, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value)
    }
}

extension AudioObjectPropertyAddress {
    static let defaultOutput = Self(kAudioHardwarePropertyDefaultOutputDevice)
    static let defaultInput = Self(kAudioHardwarePropertyDefaultInputDevice)
    static let devices = Self(kAudioHardwarePropertyDevices)
    static let processes = Self(kAudioHardwarePropertyProcessObjectList)
    static let name = Self(kAudioObjectPropertyName)
    static let deviceUID = Self(kAudioDevicePropertyDeviceUID)
    static let volume = Self(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
    static let outputMute = Self(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
    static let inputMute = Self(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)

    init(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) {
        self.init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

/// Calls back on the main thread when a property changes, until it is stopped.
@MainActor
final class AudioObjectListener {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    init?(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, onChange: @escaping @MainActor () -> Void) {
        self.object = object
        self.address = address
        block = { _, _ in MainActor.assumeIsolated { onChange() } }
        guard AudioObjectHasProperty(object, &self.address),
              AudioObjectAddPropertyListenerBlock(object, &self.address, .main, block) == noErr else { return nil }
    }

    func stop() {
        AudioObjectRemovePropertyListenerBlock(object, &address, .main, block)
    }
}
