import SwiftUI

enum StatsColour: Codable, Equatable {
    case monochrome, metric, accent, load, direction
    case custom(Double, Double, Double)

    var title: String {
        switch self {
        case .monochrome: "Monochrome"
        case .metric: "By reading"
        case .accent: "Accent"
        case .load: "By usage"
        case .direction: "By direction"
        case .custom: "Custom"
        }
    }

    func ink(_ key: Reading, data: [Double], base: NSColor) -> NSColor {
        switch self {
        case .monochrome, .direction: return base
        case .metric: return NSColor(key.tint)
        case .accent: return .controlAccentColor
        case .custom(let r, let g, let b): return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        case .load:
            guard let last = data.last else { return base }
            let ratio = last / StatsWidget.range(for: key, values: data)
            let level = key == .battery ? 1 - ratio : ratio
            return level >= 0.9 ? .systemRed : level >= 0.7 ? .systemOrange : .systemGreen
        }
    }
}

extension StatsLayout {
    mutating func setColour(_ colour: StatsColour, for reading: Reading?) {
        var choices = colours ?? [:]
        for item in reading.map({ [$0] }) ?? Reading.allCases {
            choices[item.id] = colour
        }
        colours = choices
    }

    mutating func classicStats() {
        let items: [Reading] = [.power, .cpu, .gpu, .memory, .disk, .network]
        strip = Set(items)
        order = items + order.filter { !items.contains($0) }
        for item in items {
            setStyle(item == .power ? .compact : .values, for: item)
            setColour(.monochrome, for: item)
        }
        networkBits = true
    }
}

extension MacSample {
    func barLines(_ key: Reading, bits: Bool) -> [String] {
        guard value(key) != nil else { return lines(key) }
        switch key {
        case .disk:
            return ["R " + Self.barRate(disk_io?.read_rate ?? 0), "W " + Self.barRate(disk_io?.write_rate ?? 0)]
        case .network:
            return ["↑ " + Self.barRate(links?.reduce(0) { $0 + $1.tx_rate_mbs } ?? 0, bits: bits),
                    "↓ " + Self.barRate(links?.reduce(0) { $0 + $1.rx_rate_mbs } ?? 0, bits: bits)]
        default: return lines(key)
        }
    }

    static func barRate(_ speed: Double, bits: Bool = false) -> String {
        let scaled = speed * (bits ? 8 : 1)
        let (n, unit) = scaled >= 1024 ? (scaled / 1024, "G") : scaled >= 1 ? (scaled, "M") : (scaled * 1024, "K")
        return String(format: n < 10 && n >= 1 && unit != "K" ? "%.1f" : "%.0f", n) + " " + unit + (bits ? "b/s" : "B/s")
    }
}
