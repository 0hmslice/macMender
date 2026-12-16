import CoreAudio
import Foundation
import Testing
@testable import macMender

struct ControlPanelLayoutTests {
    private func items(_ controls: ControlPanelControl..., wide: Set<ControlPanelControl> = []) -> [ControlPanelItem] {
        controls.map { ControlPanelItem(control: $0, isWide: wide.contains($0)) }
    }

    @Test func theDefaultPanelFillsFiveRowsWithoutGaps() {
        let layout = ControlPanelLayout(ControlPanelItem.default)
        #expect(layout.frames.count == ControlPanelItem.default.count)
        #expect(layout.rowCount == 5)
        #expect(layout.height == 5 * ControlPanelLayout.cell + 4 * ControlPanelLayout.gap)
        let area = layout.frames.values.reduce(0) { $0 + $1.width + ControlPanelLayout.gap }
        #expect(area == 5 * (ControlPanelLayout.width + ControlPanelLayout.gap))
    }

    @Test func aSmallControlFillsTheSpaceAWideOneLeft() throws {
        let layout = ControlPanelLayout(items(.wifi, .sound, .darkMode, wide: [.wifi]))
        let wifi = try #require(layout.frames[.wifi])
        let darkMode = try #require(layout.frames[.darkMode])
        #expect(layout.rowCount == 2)
        #expect(darkMode.minY == wifi.minY)
        #expect(darkMode.minX > wifi.maxX)
    }

    @Test func everyControlFitsWithoutOverlapping() {
        for isWide in [false, true] {
            let all = ControlPanelControl.allCases.map { ControlPanelItem(control: $0, isWide: isWide) }
            let frames = Array(ControlPanelLayout(all).frames.values)
            #expect(frames.count == all.count)
            for (index, frame) in frames.enumerated() {
                #expect(frame.minX >= 0 && frame.maxX <= ControlPanelLayout.width)
                #expect(!frames[(index + 1)...].contains { $0.intersects(frame) })
            }
        }
    }

    @Test func draggingPutsAControlWhereItIsDropped() {
        let start = items(.darkMode, .nightShift, .microphone, .screenshot)
        let end = ControlPanelLayout.moving(.darkMode, toward: CGPoint(x: 300, y: 34), in: start)
        #expect(end.map(\.control) == [.nightShift, .microphone, .screenshot, .darkMode])
        #expect(ControlPanelLayout.moving(.darkMode, toward: CGPoint(x: 36, y: 30), in: start) == start)
    }

    @Test func savedControlsSkipUnknownAndRepeatedOnes() throws {
        let json = #"{"controls":[{"control":"sound","isWide":false},{"control":"teleport","isWide":true},{"control":"sound","isWide":false}]}"#
        let settings = try JSONDecoder().decode(StatusIconSettings.self, from: Data(json.utf8))
        #expect(settings.controls == [ControlPanelItem(control: .sound)])
        #expect(try JSONDecoder().decode(StatusIconSettings.self, from: Data("{}".utf8)).controls == ControlPanelItem.default)
    }
}

struct BluetoothStatusTests {
    @Test func readsDevicesAndTheLowestBattery() throws {
        let json = #"""
        {"SPBluetoothDataType":[{
          "controller_properties":{"controller_state":"attrib_on"},
          "device_connected":[{"Sample AirPods Pro":{"device_address":"1","device_batteryLevelLeft":"80%","device_batteryLevelRight":"74%","device_batteryLevelCase":"12%"}}],
          "device_not_connected":[{"Sample Mouse":{"device_address":"2","device_minorType":"Mouse"}}]
        }]}
        """#
        let status = try #require(BluetoothStatus(systemProfile: Data(json.utf8)))
        #expect(status.isPoweredOn)
        #expect(status.summary == "Sample AirPods Pro")
        #expect(status.devices.map(\.batteryPercentage) == [74, nil])
        #expect(status.devices.map(\.symbolName) == ["airpodspro", "magicmouse.fill"])
        #expect(status.devices.map(\.canConnect) == [false, true])
    }

    @Test func offHidesWhatWasConnected() throws {
        let json = #"{"SPBluetoothDataType":[{"controller_properties":{"controller_state":"attrib_off"}}]}"#
        #expect(BluetoothStatus(systemProfile: Data(json.utf8))?.summary == "Off")
        #expect(BluetoothStatus(systemProfile: Data("[]".utf8)) == nil)
    }
}

struct AppVolumeTests {
    /// Plays constant left and right levels into outputs with the given channel counts.
    private func play(left: Float, right: Float, channels: [Int], gain: GainRamp, frames: Int = 4) -> [[Float]] {
        var input = (0..<frames).flatMap { _ in [left, right] }
        let outputs = AudioBufferList.allocate(maximumBuffers: channels.count)
        let storage = channels.map { width in
            let samples = UnsafeMutablePointer<Float>.allocate(capacity: width * frames)
            samples.initialize(repeating: 9, count: width * frames)
            return samples
        }
        defer {
            storage.forEach { $0.deallocate() }
            free(outputs.unsafeMutablePointer)
        }
        for (index, width) in channels.enumerated() {
            outputs[index] = AudioBuffer(mNumberChannels: UInt32(width), mDataByteSize: UInt32(width * frames * 4), mData: storage[index])
        }
        input.withUnsafeMutableBytes { bytes in
            StereoMix.play(AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress), into: outputs, gain: gain)
        }
        return zip(storage, channels).map { Array(UnsafeBufferPointer(start: $0, count: $1 * frames)) }
    }

    @Test func scalesBothSides() {
        #expect(play(left: 1, right: 0.5, channels: [2], gain: GainRamp(0.5)) == [[0.5, 0.25, 0.5, 0.25, 0.5, 0.25, 0.5, 0.25]])
    }

    @Test func handlesSeparateExtraAndMonoChannels() {
        #expect(play(left: 1, right: 0.5, channels: [1, 1], gain: GainRamp(1), frames: 2) == [[1, 1], [0.5, 0.5]])
        #expect(play(left: 1, right: 0.5, channels: [4], gain: GainRamp(1), frames: 1) == [[1, 0.5, 0, 0]])
        #expect(play(left: 1, right: 0.5, channels: [1], gain: GainRamp(1), frames: 1) == [[0.75]])
    }

    @Test func changesGraduallyAndThenSettles() {
        let gain = GainRamp(1)
        gain.target = 0
        #expect(play(left: 1, right: 1, channels: [1, 1], gain: gain)[0] == [1, 0.75, 0.5, 0.25])
        #expect(play(left: 1, right: 1, channels: [1, 1], gain: gain)[0] == [0, 0, 0, 0])
    }

    @Test func missingInputIsSilence() {
        let outputs = AudioBufferList.allocate(maximumBuffers: 1)
        var samples: [Float] = [1, 1]
        samples.withUnsafeMutableBytes { bytes in
            outputs[0] = AudioBuffer(mNumberChannels: 2, mDataByteSize: 8, mData: bytes.baseAddress)
            StereoMix.play(nil, into: outputs, gain: GainRamp(1))
        }
        #expect(samples == [0, 0])
        free(outputs.unsafeMutablePointer)
    }

    @available(macOS 14.2, *)
    @Test func fullVolumeIsUntouchedAndHalfIsQuieterThanHalf() {
        #expect(AppVolumeTap.gain(forVolume: 1) == 1)
        #expect(AppVolumeTap.gain(forVolume: 0.5) == 0.25)
        #expect(AppVolumeTap.gain(forVolume: -1) == 0)
    }
}
