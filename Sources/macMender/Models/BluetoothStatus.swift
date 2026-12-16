import Foundation

/// Bluetooth's power and the devices paired with this Mac.
struct BluetoothStatus: Equatable, Sendable {
    struct Device: Equatable, Identifiable, Sendable {
        /// The device's Bluetooth address.
        var id: String
        var name: String
        var isConnected: Bool
        var symbolName: String
        /// The lowest of the batteries a device reports, as with a pair of earbuds.
        var batteryPercentage: Int?
        /// Phones, tablets, and watches report no type, and choose for themselves when to connect.
        var canConnect = false
    }

    var isPoweredOn: Bool
    /// Connected devices first.
    var devices: [Device] = []

    var connected: [Device] { devices.filter(\.isConnected) }

    var summary: String {
        guard isPoweredOn else { return "Off" }
        return switch connected.count {
        case 0: "On"
        case 1: connected[0].name
        default: "\(connected.count) Devices"
        }
    }

    /// Reads the output of `system_profiler -json SPBluetoothDataType`.
    init?(systemProfile data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let section = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
              let controller = section["controller_properties"] as? [String: Any] else { return nil }
        isPoweredOn = controller["controller_state"] as? String == "attrib_on"
        devices = Self.devices(in: section["device_connected"], isConnected: true)
            + Self.devices(in: section["device_not_connected"], isConnected: false)
    }

    private static func devices(in list: Any?, isConnected: Bool) -> [Device] {
        (list as? [[String: Any]] ?? [])
            .flatMap { $0 }
            .map { name, value in
                let details = value as? [String: Any] ?? [:]
                let batteries = details.filter { $0.key.hasPrefix("device_batteryLevel") && !$0.key.hasSuffix("Case") }
                return Device(
                    id: details["device_address"] as? String ?? name,
                    name: name,
                    isConnected: isConnected,
                    symbolName: symbolName(type: details["device_minorType"] as? String, name: name),
                    batteryPercentage: batteries.values
                        .compactMap { ($0 as? String).flatMap { Int($0.filter(\.isNumber)) } }
                        .min(),
                    canConnect: details["device_minorType"] != nil
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func symbolName(type: String?, name: String) -> String {
        if let airPods = AudioSymbol.airPods(named: name) { return airPods }
        return switch type {
        case "Headphones", "Headset": "headphones"
        case "Speaker": "hifispeaker.fill"
        case "Mouse": "magicmouse.fill"
        case "Keyboard": "keyboard.fill"
        case "Trackpad": "rectangle.and.hand.point.up.left.fill"
        case "Gamepad": "gamecontroller.fill"
        default: "dot.radiowaves.left.and.right"
        }
    }
}

enum AudioSymbol {
    static func airPods(named name: String) -> String? {
        guard name.contains("AirPods") else { return nil }
        return name.contains("Pro") ? "airpodspro" : name.contains("Max") ? "airpodsmax" : "airpods"
    }
}
