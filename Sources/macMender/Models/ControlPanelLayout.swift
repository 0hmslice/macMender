import CoreGraphics
import Foundation

/// Everything that can be put in the control panel.
enum ControlPanelControl: String, CaseIterable, Codable, Identifiable, Sendable {
    case wifi, bluetooth, battery, keepAwake
    case display, sound
    case darkMode, nightShift, microphone, screenshot, lockScreen
    case launcher, clipboard, dockPreviews, windowSwitcher

    var id: String { rawValue }

    /// Sliders need the whole width; everything else can be a circle or a capsule.
    var isSlider: Bool { self == .display || self == .sound }

    var title: String {
        switch self {
        case .wifi: "Wi-Fi"
        case .bluetooth: "Bluetooth"
        case .battery: "Battery"
        case .keepAwake: "Keep Awake"
        case .display: "Display"
        case .sound: "Sound"
        case .darkMode: "Dark Mode"
        case .nightShift: "Night Shift"
        case .microphone: "Microphone"
        case .screenshot: "Screenshot"
        case .lockScreen: "Lock Screen"
        case .launcher: "Launcher"
        case .clipboard: "Clipboard"
        case .dockPreviews: "Dock Previews"
        case .windowSwitcher: "Switcher"
        }
    }
}

/// One control in the panel, and whether it is drawn wide enough to show text.
struct ControlPanelItem: Codable, Equatable, Identifiable, Sendable {
    var control: ControlPanelControl
    var isWide = false

    var id: ControlPanelControl { control }
    var columns: Int { control.isSlider ? ControlPanelLayout.columns : isWide ? 2 : 1 }

    static let `default`: [ControlPanelItem] = [
        .init(control: .wifi, isWide: true), .init(control: .bluetooth, isWide: true),
        .init(control: .battery, isWide: true), .init(control: .keepAwake, isWide: true),
        .init(control: .display), .init(control: .sound),
        .init(control: .darkMode), .init(control: .nightShift), .init(control: .microphone), .init(control: .screenshot)
    ]
}

/// Packs the controls into rows of four, each in the first space it fits.
struct ControlPanelLayout: Equatable {
    static let columns = 4
    static let cell: CGFloat = 64
    static let gap: CGFloat = 12
    static let width = CGFloat(columns) * (cell + gap) - gap

    private(set) var frames: [ControlPanelControl: CGRect] = [:]
    private(set) var rowCount = 0
    var height: CGFloat { max(0, CGFloat(rowCount) * (Self.cell + Self.gap) - Self.gap) }

    init(_ items: [ControlPanelItem]) {
        var freeColumns: [Set<Int>] = []
        for item in items {
            var row = 0
            while true {
                if row == freeColumns.count { freeColumns.append(Set(0..<Self.columns)) }
                let start = (0...(Self.columns - item.columns)).first { start in
                    (start..<start + item.columns).allSatisfy(freeColumns[row].contains)
                }
                if let start {
                    freeColumns[row].subtract(start..<start + item.columns)
                    frames[item.control] = CGRect(
                        x: CGFloat(start) * (Self.cell + Self.gap), y: CGFloat(row) * (Self.cell + Self.gap),
                        width: CGFloat(item.columns) * (Self.cell + Self.gap) - Self.gap, height: Self.cell
                    )
                    break
                }
                row += 1
            }
        }
        rowCount = freeColumns.count
    }

    /// The order that puts `control` as near as possible to where it is being dragged.
    static func moving(_ control: ControlPanelControl, toward point: CGPoint, in items: [ControlPanelItem]) -> [ControlPanelItem] {
        guard let item = items.first(where: { $0.control == control }) else { return items }
        let others = items.filter { $0.control != control }
        func distance(_ order: [ControlPanelItem]) -> CGFloat {
            guard let frame = ControlPanelLayout(order).frames[control] else { return .infinity }
            return hypot(frame.midX - point.x, frame.midY - point.y)
        }
        // The current order wins ties, so nothing shuffles without a reason.
        return (0...others.count)
            .map { index in
                var order = others
                order.insert(item, at: index)
                return order
            }
            .reduce(items) { best, order in distance(order) < distance(best) - 1 ? order : best }
    }
}
