import SwiftUI

/// How tinted the app's Liquid Glass is, from 0 (clear) to 1 (tinted).
///
/// macOS keeps its Liquid Glass slider in a global default. An app that sets the same default in
/// its own domain gets that amount for its own windows only, drawn by the system.
enum LiquidGlassTint {
    static let defaultsKey = "NSGlassTintAmount"

    /// AppKit reads the amount once and again after this notification, which it posts to itself
    /// when the system's slider moves. Without it a change would wait for the next launch.
    private static let systemChangeNotification = Notification.Name("NSGlassEffectDiffusionDidChangeNotification")

    /// On dark glass the first half of the system's range is barely visible, so it gets the
    /// first fifth of the slider and the rest is spread over what remains.
    private static let faintRange = (position: 0.2, amount: 0.5)

    static var isAdjustable: Bool {
        if #available(macOS 27.0, *) { true } else { false }
    }

    /// `nil` follows the slider in System Settings.
    static func apply(_ tint: Double?, to defaults: UserDefaults = .standard) {
        if let tint {
            defaults.set(systemAmount(for: tint), forKey: defaultsKey)
        } else {
            defaults.removeObject(forKey: defaultsKey)
        }
        NotificationCenter.default.post(name: systemChangeNotification, object: nil)
    }

    static func systemAmount(for tint: Double) -> Double {
        let tint = clamped(tint)
        guard tint > faintRange.position else { return tint / faintRange.position * faintRange.amount }
        return faintRange.amount + (tint - faintRange.position) / (1 - faintRange.position) * (1 - faintRange.amount)
    }

    static func tint(forSystemAmount amount: Double) -> Double {
        let amount = clamped(amount)
        guard amount > faintRange.amount else { return amount / faintRange.amount * faintRange.position }
        return faintRange.position + (amount - faintRange.amount) / (1 - faintRange.amount) * (1 - faintRange.position)
    }

    static func clamped(_ amount: Double) -> Double {
        amount.isFinite ? min(max(amount, 0), 1) : 0
    }
}

/// The Liquid Glass group in General: follow macOS, or choose an amount for macMender.
struct LiquidGlassSettings: View {
    @Binding var tint: Double?
    /// Whatever applies now, including the amount chosen in System Settings.
    @AppStorage(LiquidGlassTint.defaultsKey) private var systemAmount = 0.0
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Section {
            LiquidGlassSample()
            SettingsToggle(
                "Match macOS",
                detail: "Use the amount set in System Settings → Appearance. Moving the slider turns this off.",
                isOn: Binding(
                    get: { tint == nil },
                    set: { tint = $0 ? nil : LiquidGlassTint.tint(forSystemAmount: systemAmount) }
                )
            )
            SettingsSlider(
                title: "Tint",
                value: Binding(
                    get: { tint ?? LiquidGlassTint.tint(forSystemAmount: systemAmount) },
                    set: { tint = $0 }
                ),
                range: 0...1,
                step: 0.05,
                valueLabel: valueLabel,
                minimumLabel: "Clear",
                maximumLabel: "Tinted"
            )
        } header: {
            Text("Liquid Glass")
        } footer: {
            SettingsFooter(
                reduceTransparency
                    ? "Reduce Transparency is on in System Settings, so macMender uses solid panels instead of glass."
                    : "Applies to the sidebar, previews, switcher, launcher, clipboard, control panel, and macMender menu."
            )
        }
        .disabled(reduceTransparency)
    }

    private var valueLabel: String {
        (tint ?? LiquidGlassTint.tint(forSystemAmount: systemAmount)).formatted(.percent.precision(.fractionLength(0)))
    }
}

/// A piece of the real glass over strong colour, so the slider's effect is visible in place.
private struct LiquidGlassSample: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 12) {
            SettingsIconTile(systemImage: "macwindow.on.rectangle", tint: .indigo, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text("Sample").font(.headline)
                Text("This is how macMender's panels look.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .modifier(GlassPanelSurface(cornerRadius: 18, reduceTransparency: reduceTransparency, strongBorder: false))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background {
            LinearGradient(colors: [.pink, .orange, .teal, .blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}
