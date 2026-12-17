import Foundation

/// One of the system statuses macMender can draw in the menu bar.
enum StatusModule: String, CaseIterable, Codable, Identifiable, Sendable {
    case wifi
    case sound
    case battery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wifi: "Wi-Fi"
        case .sound: "Sound"
        case .battery: "Battery"
        }
    }

    var symbolName: String {
        switch self {
        case .wifi: "wifi"
        case .sound: "speaker.wave.2.fill"
        case .battery: "battery.75percent"
        }
    }

    var systemSettingsURL: URL {
        let pane = switch self {
        case .wifi: "com.apple.wifi-settings-extension"
        case .sound: "com.apple.Sound-Settings.extension"
        case .battery: "com.apple.Battery-Settings.extension"
        }
        return URL(string: "x-apple.systempreferences:\(pane)")!
    }

    /// Where Control Center records whether its own icon for this status is in the menu bar.
    var appleVisibilityKey: String {
        switch self {
        case .wifi: "NSStatusItem VisibleCC WiFi"
        case .sound: "NSStatusItem VisibleCC Sound"
        case .battery: "NSStatusItem VisibleCC Battery"
        }
    }
}

/// What is written beside the battery in the menu bar.
enum BatteryLabel: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case percentage
    case timeRemaining

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Nothing"
        case .percentage: "Percentage"
        case .timeRemaining: "Time Remaining"
        }
    }
}

/// Settings for macMender's own compact Wi-Fi, sound, and battery icons.
struct StatusIconSettings: Codable, Equatable, Sendable {
    static let spacingRange = 0...16
    static let defaultSpacing = 6

    var isEnabled = false
    var showsWiFi = true
    var showsSound = true
    var showsBattery = true
    var batteryLabel = BatteryLabel.none
    var spacing = defaultSpacing
    var controls = ControlPanelItem.default

    static let `default` = StatusIconSettings()

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        showsWiFi = try container.decodeIfPresent(Bool.self, forKey: .showsWiFi) ?? true
        showsSound = try container.decodeIfPresent(Bool.self, forKey: .showsSound) ?? true
        showsBattery = try container.decodeIfPresent(Bool.self, forKey: .showsBattery) ?? true
        batteryLabel = try container.decodeIfPresent(String.self, forKey: .batteryLabel).flatMap(BatteryLabel.init) ?? .none
        spacing = Self.clampedSpacing(try container.decodeIfPresent(Int.self, forKey: .spacing) ?? Self.defaultSpacing)
        // A control from a newer version is skipped rather than resetting the panel.
        if let saved = try container.decodeIfPresent([Lenient<ControlPanelItem>].self, forKey: .controls) {
            var seen = Set<ControlPanelControl>()
            controls = saved.compactMap(\.value).filter { seen.insert($0.control).inserted }
        }
    }

    private struct Lenient<Value: Decodable>: Decodable {
        var value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    static func clampedSpacing(_ value: Int) -> Int {
        min(spacingRange.upperBound, max(spacingRange.lowerBound, value))
    }

    /// The chosen modules, in menu bar order.
    var modules: [StatusModule] {
        StatusModule.allCases.filter(shows)
    }

    func shows(_ module: StatusModule) -> Bool {
        switch module {
        case .wifi: showsWiFi
        case .sound: showsSound
        case .battery: showsBattery
        }
    }
}

enum WiFiStatus: Equatable, Sendable {
    case unavailable
    case off
    case notConnected
    /// Signal strength in thirds, 1 to 3, so small changes do not redraw the menu bar.
    case connected(bars: Int?)

    init(isPoweredOn: Bool, rssi: Int, linked: Bool = false) {
        if !isPoweredOn {
            self = .off
        } else if rssi >= 0 || rssi <= -127 {
            // Some macOS versions hide RSSI even when the link is up.
            self = linked ? .connected(bars: nil) : .notConnected
        } else {
            self = .connected(bars: rssi >= -60 ? 3 : rssi >= -72 ? 2 : 1)
        }
    }

    var isPoweredOn: Bool {
        switch self {
        case .unavailable, .off: false
        case .notConnected, .connected: true
        }
    }

    var summary: String {
        switch self {
        case .unavailable: "No Wi-Fi on this Mac"
        case .off: "Off"
        case .notConnected: "Not connected"
        case .connected(nil): "Connected"
        case .connected(let bars): bars == 3 ? "Connected, strong signal" : bars == 2 ? "Connected, good signal" : "Connected, weak signal"
        }
    }
}

/// The connection facts people look for when a network misbehaves.
struct WiFiDetails: Equatable, Sendable {
    /// `nil` unless the person allowed Location access, which macOS requires for network names.
    var networkName: String?
    var ipAddress: String?
    var channel: String?
    var linkSpeed: String?
}

struct SoundStatus: Equatable, Sendable {
    struct Device: Equatable, Identifiable, Sendable {
        var id: UInt32
        var name: String
        var symbolName = "hifispeaker.fill"
    }

    /// 0 to 1, or `nil` when the output has no volume control, as many displays do not.
    var volume: Double?
    var isMuted = false
    var outputs: [Device] = []
    var currentOutputID: UInt32?
    var inputs: [Device] = []
    var currentInputID: UInt32?
    /// `nil` when the microphone cannot be muted, as many virtual ones cannot.
    var isInputMuted: Bool?

    var currentOutput: Device? { outputs.first { $0.id == currentOutputID } }
    var currentInput: Device? { inputs.first { $0.id == currentInputID } }

    var isSilent: Bool { isMuted || volume == 0 }

    var summary: String {
        if isSilent { return "Muted" }
        return volume.map { "\(Int(($0 * 100).rounded()))%" } ?? "No volume control"
    }
}

struct BatteryStatus: Equatable, Sendable {
    var percentage: Int
    var isCharging: Bool
    var isPluggedIn: Bool
    var minutesRemaining: Int?
    var isLowPowerMode: Bool

    var summary: String {
        isCharging ? "\(percentage)%, charging" : isPluggedIn ? "\(percentage)%, plugged in" : "\(percentage)%"
    }

    /// The text beside the icon. Time falls back to the percentage while macOS is estimating, or
    /// when a full, plugged-in battery has no time to count.
    func label(_ style: BatteryLabel) -> String? {
        switch style {
        case .none: nil
        case .percentage: "\(percentage)%"
        case .timeRemaining:
            minutesRemaining.map { "\($0 / 60):" + String(format: "%02d", $0 % 60) } ?? "\(percentage)%"
        }
    }

    /// "2 hr, 10 min until full", or `nil` while macOS is still working it out.
    var timeDescription: String? {
        guard let minutesRemaining, minutesRemaining > 0 else { return nil }
        let duration = Duration.seconds(minutesRemaining * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return isPluggedIn ? "\(duration) until full" : "\(duration) left"
    }
}

/// The slower-changing facts System Settings keeps on separate pages.
struct BatteryDetails: Equatable, Sendable {
    var maximumCapacity: String?
    var cycleCount: Int?
    var adapterWatts: Int?

    /// Reads the output of `system_profiler -json SPPowerDataType`, so the numbers match Apple's.
    init?(systemProfile data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPPowerDataType"] as? [[String: Any]] else { return nil }
        for section in sections {
            if let health = section["sppower_battery_health_info"] as? [String: Any] {
                maximumCapacity = health["sppower_battery_health_maximum_capacity"] as? String
                cycleCount = health["sppower_battery_cycle_count"] as? Int
            }
            if let watts = section["sppower_ac_charger_watts"] as? String {
                adapterWatts = Int(watts)
            }
        }
    }
}

/// Places the icons side by side and says which one a click landed on.
struct StatusIconLayout: Equatable {
    struct Segment: Equatable {
        var module: StatusModule
        var minX: CGFloat
        var width: CGFloat
        var maxX: CGFloat { minX + width }
    }

    var segments: [Segment]
    var width: CGFloat

    init(widths: [(module: StatusModule, width: CGFloat)], spacing: CGFloat) {
        var x: CGFloat = 0
        segments = widths.map { item in
            defer { x += item.width + spacing }
            return Segment(module: item.module, minX: x, width: item.width)
        }
        width = segments.last?.maxX ?? 0
    }

    /// The icon under `x`, or the closest one when the click is in a gap or at an edge.
    func module(at x: CGFloat) -> StatusModule? {
        segments.min { distance(from: x, to: $0) < distance(from: x, to: $1) }?.module
    }

    private func distance(from x: CGFloat, to segment: Segment) -> CGFloat {
        max(segment.minX - x, x - segment.maxX, 0)
    }
}
