import AppKit

enum StatsWidget: String, Codable, CaseIterable, Identifiable {
    case values = "Numbers", compact = "Value", icon = "Icon"
    case line = "Line", area = "Area", bars = "Bars"
    case ring = "Ring", gauge = "Gauge", meter = "Meter"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .values: "textformat.123"
        case .compact: "number"
        case .area: "chart.line.uptrend.xyaxis"
        case .meter: "chart.bar.xaxis"
        case .line: "chart.xyaxis.line"
        case .bars: "chart.bar.fill"
        case .ring: "circle.dashed"
        case .gauge: "gauge.with.dots.needle.67percent"
        case .icon: "square.grid.2x2"
        }
    }

    static func range(for key: Reading, values: [Double]) -> Double {
        switch key {
        case .cpu, .memory, .storage, .battery, .gpu, .temperature: 100
        default: max(1, values.max() ?? 0)
        }
    }

    func width(for key: Reading) -> CGFloat {
        switch self {
        case .ring, .gauge, .icon: 26
        case .meter: 36
        case .compact where key == .power: 42
        case .compact: key == .network || key == .disk ? 68 : 46
        case .values where key == .network || key == .disk: 59
        case .values where key == .cpu || key == .gpu || key == .memory: 35
        default: key.width
        }
    }

    func draw(key: Reading, at x: CGFloat, lines: [String], data: [Double], colour: StatsColour = .monochrome,
              base: NSColor = .black, bits: Bool = false) {
        let ink = colour.ink(key, data: data, base: base)
        let middle = (x + width(for: key) / 2).rounded()
        ink.set()
        if self != .values && (data.isEmpty || lines.last == "—") {
            ("—" as NSString).draw(at: NSPoint(x: middle - 6, y: 2), withAttributes: [.foregroundColor: ink])
            return
        }
        guard self != .values, let last = data.last else {
            for (i, line) in lines.enumerated() {
                let heading = i == 0 && key != .disk && key != .network
                let split = colour == .direction && (key == .disk || key == .network)
                let rate = key == .disk || key == .network
                let text = NSAttributedString(string: line, attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: rate ? 9.5 : heading ? 9 : 10, weight: rate ? .medium : .semibold),
                    .foregroundColor: split ? (i == 0 ? NSColor.systemOrange : NSColor.systemCyan) : ink
                ])
                text.draw(at: CGPoint(x: (middle - text.size().width / 2).rounded(), y: i == 0 ? 9 : -1))
            }
            return
        }
        let peak = Self.range(for: key, values: data)
        let fraction = min(1, max(0, last / peak))
        switch self {
        case .values: break
        case .compact:
            let text = (key == .disk || key == .network ? MacSample.barRate(last, bits: key == .network && bits) : lines.last ?? "—") as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: ink]
            text.draw(at: NSPoint(x: (middle - text.size(withAttributes: attrs).width / 2).rounded(), y: 3), withAttributes: attrs)
        case .meter:
            for index in 0..<8 {
                ink.withAlphaComponent(Double(index) < fraction * 8 ? 1 : 0.24).setFill()
                NSBezierPath(roundedRect: NSRect(x: x + 2 + CGFloat(index) * 4, y: 4, width: 3, height: 12), xRadius: 1, yRadius: 1).fill()
            }
        case .icon:
            guard let icon = NSImage(systemSymbolName: key.icon, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 14, weight: .medium)) else { return }
            let scale = 18 / max(icon.size.width, icon.size.height)
            let w = (icon.size.width * scale).rounded(), h = (icon.size.height * scale).rounded()
            let rect = NSRect(x: (middle - w / 2).rounded(), y: (10 - h / 2).rounded(), width: w, height: h)
            icon.draw(in: rect)
            ink.setFill()
            rect.fill(using: .sourceAtop)
        case .line, .area, .bars:
            let points = Array(data.suffix(self == .bars ? 10 : 30))
            let pointsToDraw = points.count == 1 && self != .bars ? points + points : points
            let step = (key.width - 6) / Double(max(1, pointsToDraw.count - (self == .bars ? 0 : 1)))
            let path = NSBezierPath()
            for (offset, value) in pointsToDraw.enumerated() {
                let position = x + 3 + CGFloat(offset) * step
                let height = max(1, min(1, value / peak) * 16)
                if self == .bars {
                    NSRect(x: position, y: 2, width: max(1, step - 1), height: height).fill()
                } else {
                    let point = NSPoint(x: position, y: 2 + height)
                    if offset == 0 { path.move(to: point) } else { path.line(to: point) }
                }
            }
            path.lineWidth = 1.5
            path.lineJoinStyle = .round
            path.stroke()
            if self == .area {
                path.line(to: NSPoint(x: x + key.width - 3, y: 1))
                path.line(to: NSPoint(x: x + 3, y: 1))
                path.close()
                ink.withAlphaComponent(0.45).setFill()
                path.fill()
            }
        case .ring, .gauge:
            let start: CGFloat = self == .ring ? 90 : 215
            let span: CGFloat = self == .ring ? 360 : 250
            let center = NSPoint(x: middle, y: self == .ring ? 10 : 8)
            for progress in [1.0, fraction] {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: 8, startAngle: start, endAngle: start - span * progress, clockwise: true)
                arc.lineWidth = 3
                arc.lineCapStyle = .round
                ink.withAlphaComponent(progress == 1 && fraction < 1 ? 0.3 : 1).setStroke()
                if progress > 0 { arc.stroke() }
            }
            if self == .gauge {
                let angle = (start - span * fraction) * .pi / 180
                let needle = NSBezierPath()
                needle.move(to: center)
                needle.line(to: NSPoint(x: middle + 5 * cos(angle), y: center.y + 5 * sin(angle)))
                needle.lineWidth = 2
                ink.setStroke()
                needle.stroke()
            }
        }
    }
}

extension StatsLayout {
    mutating func setStyle(_ style: StatsWidget, for key: Reading?) {
        var choices = widgets ?? [:]
        for item in key.map({ [$0] }) ?? Reading.allCases { choices[item.id] = style }
        widgets = choices
    }
}

extension StatsWidget {
    static func strip(keys: [Reading], widgets: [String: StatsWidget], sample: MacSample,
                      history: [Reading: [Double]], colours: [String: StatsColour] = [:],
                      bits: Bool = false, foreground: NSColor = .labelColor) -> NSImage {
        let palette = keys.map { colours[$0.id] ?? .monochrome }
        let template = palette.allSatisfy { $0 == .monochrome }
        let base: NSColor = template ? .black : foreground
        let styles = keys.map { widgets[$0.id] ?? .values }
        let width = keys.indices.reduce(CGFloat(24)) { $0 + styles[$1].width(for: keys[$1]) }
        let points = keys.map { Array((history[$0] ?? []).suffix(30)) }
        let lines = keys.map { sample.barLines($0, bits: bits) }
        let image = NSImage(size: NSSize(width: width, height: 20), flipped: false) { _ in
            MacMenderStatusIcon.makeImage().draw(at: NSPoint(x: 0, y: 1), from: .zero, operation: .sourceOver, fraction: 1)
            base.setFill()
            NSRect(x: 0, y: 0, width: 24, height: 20).fill(using: .sourceAtop)
            var x: CGFloat = 24
            for (index, key) in keys.enumerated() {
                let style = styles[index]
                style.draw(key: key, at: x, lines: lines[index], data: points[index],
                           colour: palette[index], base: base, bits: bits)
                x += style.width(for: key)
            }
            return true
        }
        image.isTemplate = template
        return image
    }
}
