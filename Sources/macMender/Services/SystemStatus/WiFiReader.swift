import CoreLocation
import CoreWLAN
import Foundation
import SystemConfiguration

/// Reads and switches Wi-Fi.
///
/// macOS only reveals network names to apps with Location access. Everything else works without it,
/// so macMender asks only when someone chooses to see the name.
@MainActor
final class WiFiReader: NSObject {
    var onChange: (() -> Void)?
    private var isMonitoring = false
    private lazy var locationManager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        return manager
    }()
    private static let events: [CWEventType] = [.powerDidChange, .linkDidChange, .linkQualityDidChange]

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true
        let client = CWWiFiClient.shared()
        client.delegate = self
        for event in Self.events { try? client.startMonitoringEvent(with: event) }
    }

    func stop() {
        guard isMonitoring else { return }
        isMonitoring = false
        let client = CWWiFiClient.shared()
        for event in Self.events { try? client.stopMonitoringEvent(with: event) }
        client.delegate = nil
    }

    /// Core WLAN answers through another process, so this stays off the main thread.
    nonisolated func read() async -> WiFiStatus {
        guard let interface = CWWiFiClient.shared().interface() else { return .unavailable }
        return Self.status(interface)
    }

    private nonisolated static func status(_ interface: CWInterface) -> WiFiStatus {
        let rssi = interface.rssiValue()
        let active = interface.interfaceName.flatMap { name -> Bool? in
            let key = "State:/Network/Interface/\(name)/Link" as CFString
            return (SCDynamicStoreCopyValue(nil, key) as? [String: Any])?["Active"] as? Bool
        }
        return WiFiStatus(isPoweredOn: interface.powerOn(), rssi: rssi,
                          linked: active ?? (interface.transmitRate() > 0 && interface.interfaceMode() == .station))
    }

    nonisolated func readDetails() async -> WiFiDetails {
        guard let interface = CWWiFiClient.shared().interface(), case .connected = Self.status(interface) else { return WiFiDetails() }
        let speed = interface.transmitRate()
        return WiFiDetails(
            networkName: interface.ssid(),
            ipAddress: interface.interfaceName.flatMap(Self.ipAddress),
            channel: interface.wlanChannel().map(Self.describe),
            linkSpeed: speed > 0 ? "\(Int(speed)) Mbps" : nil
        )
    }

    /// Whether asking would show the macOS prompt, rather than having been answered already.
    var canAskForNetworkName: Bool { locationManager.authorizationStatus == .notDetermined }

    func askForNetworkName() { locationManager.requestWhenInUseAuthorization() }

    private nonisolated static func describe(_ channel: CWChannel) -> String {
        let band: String? = switch channel.channelBand {
        case .band2GHz: "2.4 GHz"
        case .band5GHz: "5 GHz"
        case .band6GHz: "6 GHz"
        default: nil
        }
        return ["\(channel.channelNumber)", band.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
    }

    private nonisolated static func ipAddress(of interfaceName: String) -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }).compactMap({ $0?.pointee }) {
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: entry.ifa_name) == interfaceName else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            return host.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }
        return nil
    }

    nonisolated func setPower(_ isOn: Bool) async throws {
        try CWWiFiClient.shared().interface()?.setPower(isOn)
    }

    nonisolated private func announce() {
        Task { @MainActor [weak self] in self?.onChange?() }
    }
}

extension WiFiReader: CWEventDelegate {
    nonisolated func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { announce() }
    nonisolated func linkDidChangeForWiFiInterface(withName interfaceName: String) { announce() }
    nonisolated func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) { announce() }
}

extension WiFiReader: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { announce() }
}
