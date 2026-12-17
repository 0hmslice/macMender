import AppKit

/// What the menu bar shows for each status at one moment.
struct StatusIconContent: Equatable {
    var wifi: WiFiStatus
    var sound: SoundStatus
    var battery: BatteryStatus?
    var settings: StatusIconSettings

    /// A Mac without a battery has nothing to show for one.
    var modules: [StatusModule] {
        settings.modules.filter { $0 != .battery || battery != nil }
    }

    func summary(for module: StatusModule) -> String {
        switch module {
        case .wifi: wifi.summary
        case .sound: sound.summary
        case .battery: battery?.summary ?? "No battery"
        }
    }

    var accessibilityValue: String {
        modules.map { "\($0.title): \(summary(for: $0))" }.joined(separator: ". ")
    }
}

/// Draws the statuses as one template image, so macOS tints them like any other menu bar icon.
enum StatusIconRenderer {
    static let height: CGFloat = 18
    private static let batteryBody = NSSize(width: 23, height: 12)
    private static let batteryWidth: CGFloat = 26
    private static let labelGap: CGFloat = 3
    private static var labelFont: NSFont { NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium) }

    static func layout(for content: StatusIconContent) -> StatusIconLayout {
        StatusIconLayout(
            widths: content.modules.map { ($0, width(of: $0, in: content)) },
            spacing: CGFloat(content.settings.spacing)
        )
    }

    static func image(for content: StatusIconContent) -> NSImage {
        let layout = layout(for: content)
        let image = NSImage(size: NSSize(width: max(1, layout.width), height: height), flipped: false) { _ in
            for segment in layout.segments {
                draw(segment.module, at: segment.minX, content: content)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func width(of module: StatusModule, in content: StatusIconContent) -> CGFloat {
        switch module {
        case .wifi:
            wifiSymbol()?.size.width.rounded(.up) ?? height
        case .sound:
            // The waves keep their room at every volume, so the icons beside them stay put.
            symbol(content.sound.isSilent ? "speaker.slash.fill" : "speaker.wave.3.fill")?.size.width.rounded(.up) ?? height
        case .battery:
            batteryWidth + (batteryText(in: content).map { ceil($0.size().width) + labelGap } ?? 0)
        }
    }

    private static func draw(_ module: StatusModule, at x: CGFloat, content: StatusIconContent) {
        switch module {
        case .wifi: drawWiFi(content.wifi, at: x)
        case .sound: drawSound(content.sound, at: x)
        case .battery:
            guard let battery = content.battery else { return }
            var batteryX = x
            if let text = batteryText(in: content) {
                let size = text.size()
                text.draw(at: NSPoint(x: x, y: (height - size.height) / 2))
                batteryX += ceil(size.width) + labelGap
            }
            drawBattery(battery, at: batteryX)
        }
    }

    private static func drawWiFi(_ status: WiFiStatus, at x: CGFloat) {
        let image = switch status {
        case .unavailable, .off: wifiSymbol("wifi.slash")
        case .notConnected: wifiSymbol(value: 0)
        case .connected(let bars): wifiSymbol(value: Double(bars ?? 3) / 3)
        }
        draw(image, at: x, raisedBy: 1)
    }

    private static func drawSound(_ status: SoundStatus, at x: CGFloat) {
        draw(
            status.isSilent ? symbol("speaker.slash.fill") : symbol("speaker.wave.3.fill", value: status.volume ?? 1),
            at: x
        )
    }

    private static func draw(_ image: NSImage?, at x: CGFloat, raisedBy offset: CGFloat = 0) {
        guard let image else { return }
        image.draw(at: NSPoint(x: x, y: (height - image.size.height) / 2 + offset), from: .zero, operation: .sourceOver, fraction: 1)
    }

    /// A solid body whose filled part is the charge, like the battery macOS draws.
    private static func drawBattery(_ status: BatteryStatus, at x: CGFloat) {
        let body = NSRect(x: x, y: (height - batteryBody.height) / 2, width: batteryBody.width, height: batteryBody.height)
        let shape = NSBezierPath(roundedRect: body, xRadius: 3.8, yRadius: 3.8)
        NSColor.black.withAlphaComponent(0.4).set()
        shape.fill()
        let tip = NSBezierPath()
        tip.move(to: NSPoint(x: body.maxX + 1, y: body.midY - 2.2))
        tip.appendArc(withCenter: NSPoint(x: body.maxX + 0.6, y: body.midY), radius: 2.2, startAngle: -80, endAngle: 80)
        tip.close()
        tip.fill()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSColor.black.set()
        // A sliver stays visible near empty, when the level matters most.
        NSRect(x: body.minX, y: body.minY, width: max(2.5, body.width * CGFloat(status.percentage) / 100), height: body.height).fill()
        NSGraphicsContext.restoreGraphicsState()

        if status.isPluggedIn {
            drawBolt(centeredAt: NSPoint(x: body.midX, y: body.midY))
        }
    }

    private static func drawBolt(centeredAt center: NSPoint) {
        guard let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12.5, weight: .semibold)) else { return }
        let origin = NSPoint(x: center.x - bolt.size.width / 2, y: center.y - bolt.size.height / 2)
        // Cut a halo first so the bolt reads against both a full and an empty battery.
        let halo = 1.1
        for step in 0..<12 {
            let angle = Double(step) * .pi / 6
            bolt.draw(
                at: NSPoint(x: origin.x + halo * cos(angle), y: origin.y + halo * sin(angle)),
                from: .zero, operation: .destinationOut, fraction: 1
            )
        }
        bolt.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
    }

    private static func batteryText(in content: StatusIconContent) -> NSAttributedString? {
        content.battery?.label(content.settings.batteryLabel).map {
            NSAttributedString(string: $0, attributes: [.font: labelFont, .foregroundColor: NSColor.black])
        }
    }

    /// Slightly larger than the speaker, which is how macOS balances the two.
    private static func wifiSymbol(_ name: String = "wifi", value: Double = 1) -> NSImage? {
        symbol(name, value: value, pointSize: 15)
    }

    private static func symbol(_ name: String, value: Double = 1, pointSize: CGFloat = 13.5) -> NSImage? {
        NSImage(systemSymbolName: name, variableValue: value, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium))
    }
}
