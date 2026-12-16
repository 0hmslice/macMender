import AppKit
import Combine
import IOBluetooth

/// The switches in the control panel that have no public API: brightness, Dark Mode, Night Shift,
/// and Bluetooth.
///
/// Nothing here runs until the panel opens. A control whose private function is missing reports
/// `nil`, and the panel leaves it out.
@MainActor
final class SystemControls: ObservableObject {
    /// 0 to 1.
    @Published private(set) var brightness: Double?
    @Published private(set) var isDarkMode: Bool?
    @Published private(set) var isNightShiftOn: Bool?
    @Published private(set) var bluetooth: BluetoothStatus?
    /// The address of the device being connected or disconnected.
    @Published private(set) var busyDevice: String?

    private lazy var nightShift = NightShift()

    /// Follows changes made with the keyboard or in System Settings for as long as it is awaited.
    func follow() async {
        await refreshBluetooth()
        while !Task.isCancelled {
            refreshDisplay()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func refreshDisplay() {
        update(\.brightness, to: DisplayBrightness.read())
        update(\.isDarkMode, to: SystemAppearance.isDark)
        update(\.isNightShiftOn, to: nightShift?.isOn)
    }

    func setBrightness(_ value: Double) {
        DisplayBrightness.set(value)
        update(\.brightness, to: DisplayBrightness.read())
    }

    func toggleDarkMode() {
        guard let isDarkMode else { return }
        SystemAppearance.setDark(!isDarkMode)
        self.isDarkMode = !isDarkMode
    }

    func toggleNightShift() {
        guard let isNightShiftOn else { return }
        nightShift?.set(!isNightShiftOn)
        self.isNightShiftOn = !isNightShiftOn
    }

    var canSwitchBluetooth: Bool { BluetoothPower.canSet }

    func setBluetoothEnabled(_ isOn: Bool) {
        bluetooth?.isPoweredOn = isOn
        BluetoothPower.set(isOn)
        Task {
            // The controller takes a moment; then show what really happened.
            try? await Task.sleep(for: .seconds(1.5))
            await refreshBluetooth()
        }
    }

    /// macOS asks for Bluetooth access the first time.
    func toggleConnection(of device: BluetoothStatus.Device) {
        guard busyDevice == nil, let target = IOBluetoothDevice(addressString: device.id) else { return }
        busyDevice = device.id
        Task {
            if device.isConnected {
                target.closeConnection()
            } else {
                await BluetoothConnection.open(target)
            }
            // The device's sound and battery services settle after the connection does.
            try? await Task.sleep(for: .seconds(1))
            await refreshBluetooth()
            busyDevice = nil
        }
    }

    func refreshBluetooth() async {
        update(\.bluetooth, to: await Self.readBluetooth())
    }

    private nonisolated static func readBluetooth() async -> BluetoothStatus? {
        SystemProfiler.read("SPBluetoothDataType").flatMap(BluetoothStatus.init(systemProfile:))
    }

    private func update<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<SystemControls, Value>, to value: Value) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}

/// The built-in display's backlight, or the main display's when it can be changed.
private enum DisplayBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool

    private static let get = PrivateSymbol.resolve("DisplayServicesGetBrightness", framework: "DisplayServices", as: Get.self)
    private static let set = PrivateSymbol.resolve("DisplayServicesSetBrightness", framework: "DisplayServices", as: Set.self)
    private static let canChange = PrivateSymbol.resolve("DisplayServicesCanChangeBrightness", framework: "DisplayServices", as: CanChange.self)

    private static var display: CGDirectDisplayID? {
        guard let canChange else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count)
        let adjustable = displays.prefix(Int(count)).filter(canChange)
        return adjustable.first { CGDisplayIsBuiltin($0) != 0 } ?? adjustable.first
    }

    static func read() -> Double? {
        guard let get, set != nil, let display else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    static func set(_ value: Double) {
        guard let display else { return }
        _ = set?(display, Float(min(1, max(0, value))))
    }
}

private enum SystemAppearance {
    private static let getTheme = PrivateSymbol.resolve(
        "SLSGetAppearanceThemeLegacy", framework: "SkyLight", as: (@convention(c) () -> Int32).self
    )
    private static let setTheme = PrivateSymbol.resolve(
        "SLSSetAppearanceThemeLegacy", framework: "SkyLight", as: (@convention(c) (Int32) -> Void).self
    )

    static var isDark: Bool? { setTheme == nil ? nil : getTheme.map { $0() == 1 } }
    static func setDark(_ isDark: Bool) { setTheme?(isDark ? 1 : 0) }
}

private enum BluetoothPower {
    private static let setPower = PrivateSymbol.resolve(
        "IOBluetoothPreferenceSetControllerPowerState", framework: "IOBluetooth", as: (@convention(c) (Int32) -> Void).self
    )

    static var canSet: Bool { setPower != nil }
    static func set(_ isOn: Bool) { setPower?(isOn ? 1 : 0) }
}

/// Waits for a device to answer, without blocking the panel meanwhile.
@MainActor
private final class BluetoothConnection: NSObject {
    private var continuation: CheckedContinuation<Void, Never>?

    static func open(_ device: IOBluetoothDevice) async {
        let connection = BluetoothConnection()
        await withCheckedContinuation { continuation in
            connection.continuation = continuation
            if device.openConnection(connection) != kIOReturnSuccess { connection.finish() }
        }
        // IOBluetooth does not retain the object it calls back.
        withExtendedLifetime(connection) {}
    }

    private func finish() {
        continuation?.resume()
        continuation = nil
    }

    /// Called by IOBluetooth on the main thread.
    @objc func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) { finish() }
}

/// The parts of CoreBrightness' `CBBlueLightClient` used here.
@objc private protocol BlueLightClient {
    @objc(getBlueLightStatus:) func getStatus(_ status: UnsafeMutableRawPointer) -> Bool
    @objc(setEnabled:) func setEnabled(_ isEnabled: Bool) -> Bool
}

@MainActor
private final class NightShift {
    private let client: BlueLightClient

    init?() {
        PrivateSymbol.load("CoreBrightness")
        guard let type = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        let object = type.init()
        guard object.responds(to: #selector(BlueLightClient.getStatus(_:))),
              object.responds(to: #selector(BlueLightClient.setEnabled(_:))) else { return nil }
        client = unsafeBitCast(object, to: BlueLightClient.self)
    }

    var isOn: Bool? {
        // The struct is smaller than this; its second byte says whether the display is warm now.
        var status = [UInt8](repeating: 0, count: 64)
        let succeeded = status.withUnsafeMutableBytes { client.getStatus($0.baseAddress!) }
        return succeeded ? status[1] != 0 : nil
    }

    func set(_ isOn: Bool) { _ = client.setEnabled(isOn) }
}
