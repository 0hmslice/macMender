import AppKit
import SwiftUI

/// The glass Control Center is made of, which SwiftUI does not offer. Beside regular glass it lets
/// more colour through, has brighter edges, and stays the same in light and dark mode.
@available(macOS 26.0, *)
private struct SystemPanelGlass: NSViewRepresentable {
    static let isAvailable = NSGlassEffectView.instancesRespond(to: Selector(("set_variant:")))

    /// Measured against Control Center over white, grey, and coloured windows.
    private static let variant = 9
    /// At the "Tinted" end of the slider. Black keeps the edges bright and white labels readable.
    private static let strongestTint = 0.6

    var radius: CGFloat
    var tint: Double

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.setValue(Self.variant, forKey: "_variant")
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        view.cornerRadius = radius
        view.tintColor = tint > 0 ? .black.withAlphaComponent(tint * Self.strongestTint) : nil
    }
}

private struct ControlPanelGlassModifier: ViewModifier {
    var radius: CGFloat
    var id: String
    var namespace: Namespace.ID
    @Environment(\.controlPanelTint) private var tint
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), SystemPanelGlass.isAvailable, !reduceTransparency, contrast == .standard {
            content.background {
                SystemPanelGlass(radius: radius, tint: tint).matchedGeometryEffect(id: id, in: namespace)
            }
        } else {
            content.macMenderGlassSurface(radius: radius)
        }
    }
}

extension EnvironmentValues {
    /// How tinted the panel's glass is, from 0 to 1. Control Center's glass ignores the amount set
    /// in macOS, so this is only macMender's own slider.
    @Entry var controlPanelTint = 0.0
}

extension View {
    /// Glass that grows or shrinks into whichever surface next appears with the same `id`.
    func controlPanelGlass(radius: CGFloat, id: String, in namespace: Namespace.ID) -> some View {
        modifier(ControlPanelGlassModifier(radius: radius, id: id, namespace: namespace))
    }

    /// Draws by adding light to the glass, as Control Center does with its quieter text, so it takes
    /// on the colour behind the panel instead of greying it.
    func controlPanelGlow(_ amount: ControlPanelGlow) -> some View {
        foregroundStyle(.white.opacity(amount.rawValue)).blendMode(.plusLighter)
    }
}

enum ControlPanelGlow: Double {
    case secondaryText = 0.53
    case track = 0.08
}

private extension EnvironmentValues {
    @Entry var controlPanelRevealed = true
}

/// Keep the entrance state above detail and editing views so navigating back never replays it.
struct ControlPanelEntrance: ViewModifier {
    let anchor: UnitPoint
    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.controlPanelRevealed, revealed || reduceMotion)
            .scaleEffect(revealed || reduceMotion ? 1 : 0.64, anchor: anchor)
            .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.14), value: revealed)
            .onAppear { revealed = true }
    }
}

struct ControlPanelRowEntrance: ViewModifier {
    let row: Int
    @Environment(\.controlPanelRevealed) private var revealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: revealed ? 1 : 0.94, y: revealed ? 1 : 0.75, anchor: .top)
            .offset(y: revealed ? 0 : -14 - CGFloat(row) * 5)
            .opacity(revealed ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.24)
                .delay(Double(row) * 0.023), value: revealed)
    }
}
