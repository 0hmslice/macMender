import CoreAudio
import Foundation

/// Plays one app's sound at a chosen volume.
///
/// A Core Audio tap takes the app's sound before it reaches the speakers, and a private device
/// plays it back, scaled, on the same output. The Mac's own volume still applies on top. If
/// macMender quits, macOS removes the tap and the app sounds normal again.
@available(macOS 14.2, *)
@MainActor
final class AppVolumeTap {
    private let gain: GainRamp
    private let description: CATapDescription
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private var isPlaying = false

    init?(processes: [AudioObjectID], outputUID: String, volume: Double) {
        gain = GainRamp(Self.gain(forVolume: volume))
        description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.name = "macMender app volume"
        description.isPrivate = true
        // Muted from the start, so an app never bursts out at full volume when it begins to play.
        description.muteBehavior = .muted
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return nil }

        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "macMender app volume",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID, kAudioSubDeviceInputChannelsKey: 0]],
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
            ]
        ]
        guard AudioHardwareCreateAggregateDevice(composition as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&ioProc, device, nil, Self.playback(gain)) == noErr else {
            stop()
            return nil
        }
        ignoreMicrophone()
    }

    func setVolume(_ volume: Double) {
        gain.target = Self.gain(forVolume: volume)
    }

    /// Follows helper processes as the app starts and ends them.
    func setProcesses(_ processes: [AudioObjectID]) {
        guard Set(processes) != Set(description.__processes.map(\.uint32Value)) else { return }
        description.__processes = processes.map { NSNumber(value: $0) }
        var address = AudioObjectPropertyAddress(kAudioTapPropertyDescription)
        var description = description
        withUnsafeMutablePointer(to: &description) {
            _ = AudioObjectSetPropertyData(tap, &address, 0, nil, UInt32(MemoryLayout<CATapDescription>.size), $0)
        }
    }

    /// Runs only while the app makes sound, so a quiet app keeps neither the speakers nor the Mac awake.
    func setPlaying(_ shouldPlay: Bool) {
        guard let ioProc, shouldPlay != isPlaying else { return }
        isPlaying = shouldPlay
        _ = shouldPlay ? AudioDeviceStart(device, ioProc) : AudioDeviceStop(device, ioProc)
    }

    func stop() {
        setPlaying(false)
        if let ioProc { AudioDeviceDestroyIOProcID(device, ioProc) }
        ioProc = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    /// A headset is an output and a microphone in one device. This leaves the microphone off, so
    /// turning an app down never looks, to macOS or to the person, like listening.
    private func ignoreMicrophone() {
        let streams = device.objects(.init(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)).count
        guard streams > 1, let ioProc else { return }
        let size = MemoryLayout<AudioHardwareIOProcStreamUsage>.size + (streams - 1) * MemoryLayout<UInt32>.size
        let memory = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment)
        defer { memory.deallocate() }
        memory.initializeMemory(as: UInt8.self, repeating: 0, count: size)
        let usage = memory.assumingMemoryBound(to: AudioHardwareIOProcStreamUsage.self)
        usage.pointee.mIOProc = unsafeBitCast(ioProc, to: UnsafeMutableRawPointer.self)
        usage.pointee.mNumberStreams = UInt32(streams)
        let firstStream = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!
        memory.storeBytes(of: 1, toByteOffset: firstStream + (streams - 1) * MemoryLayout<UInt32>.size, as: UInt32.self)
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(size), memory)
    }

    /// Hearing is closer to logarithmic than linear; squaring makes half the slider sound about half as loud.
    nonisolated static func gain(forVolume volume: Double) -> Float {
        let volume = min(1, max(0, volume))
        return Float(volume * volume)
    }

    /// Runs on Core Audio's real-time thread: no locks, no allocation, no Swift concurrency.
    private nonisolated static func playback(_ gain: GainRamp) -> AudioDeviceIOBlock {
        { _, input, _, output, _ in
            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let outputs = UnsafeMutableAudioBufferListPointer(output)
            // The tap follows any streams the output device has of its own.
            StereoMix.play(inputs.last, into: outputs, gain: gain)
        }
    }
}

/// The volume shared with the real-time thread, moved gradually so that changes do not click.
final class GainRamp: @unchecked Sendable {
    /// A single aligned word each: `target` is written by the main thread, `current` by the audio thread.
    private let values: UnsafeMutablePointer<Float>

    init(_ gain: Float) {
        values = .allocate(capacity: 2)
        values.initialize(repeating: gain, count: 2)
    }

    deinit { values.deallocate() }

    var target: Float {
        get { values[0] }
        set { values[0] = newValue }
    }

    var current: Float {
        get { values[1] }
        set { values[1] = newValue }
    }
}

enum StereoMix {
    /// Copies interleaved stereo into the first two channels of `outputs`, however they are laid out,
    /// and silences the rest. A mono output gets the average of both sides.
    static func play(_ input: AudioBuffer?, into outputs: UnsafeMutableAudioBufferListPointer, gain: GainRamp) {
        let channels = Int(input?.mNumberChannels ?? 0)
        let samples = input?.mData?.assumingMemoryBound(to: Float.self)
        let frames = channels > 0 ? Int(input?.mDataByteSize ?? 0) / (MemoryLayout<Float>.size * channels) : 0
        let outputChannels = outputs.reduce(0) { $0 + Int($1.mNumberChannels) }
        let start = gain.current
        let end = gain.target
        var firstChannel = 0

        for buffer in outputs {
            let width = Int(buffer.mNumberChannels)
            defer { firstChannel += width }
            guard let destination = buffer.mData?.assumingMemoryBound(to: Float.self), width > 0 else { continue }
            let length = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * width)
            let step = length > 0 ? (end - start) / Float(length) : 0
            for frame in 0..<length {
                let level = start + step * Float(frame)
                for offset in 0..<width {
                    let channel = firstChannel + offset
                    guard let samples, frame < frames, channel < 2 else {
                        destination[frame * width + offset] = 0
                        continue
                    }
                    let left = samples[frame * channels]
                    let right = samples[frame * channels + min(1, channels - 1)]
                    let sample = outputChannels == 1 ? (left + right) / 2 : channel == 0 ? left : right
                    destination[frame * width + offset] = sample * level
                }
            }
        }
        gain.current = end
    }
}
