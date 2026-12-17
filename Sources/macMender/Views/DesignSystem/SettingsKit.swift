import AppKit
import SwiftUI

// One layout for every settings page: a native grouped form, a page header, and a small set of
// rows. Pages compose these instead of drawing their own cards so spacing, widths, and control
// placement stay identical from page to page.

extension SettingsSection {
    /// The colour of this section's icon tile in the sidebar and page header.
    var tint: Color {
        switch self {
        case .overview: .blue
        case .launcher: .pink
        case .quickCapture: .indigo
        case .clipboard: Color(red: 0.91, green: 0.65, blue: 0.10)
        case .dockPreviews: .indigo
        case .windowSwitcher: .purple
        case .dockSettings: .cyan
        case .input: .orange
        case .keepAwake: .brown
        case .statistics: .blue
        case .cleaner: .teal
        case .menuBarSpacing: .mint
        case .general: .gray
        case .profiles: .blue
        case .privacy: .green
        case .advanced: Color(nsColor: .systemGray)
        }
    }
}

/// SF Symbols include typographic side bearings. A square tile needs the visible
/// ink centred, independently of the text baseline and the sidebar's label style.
@MainActor
private enum TileGlyph {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(_ name: String) -> NSImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 80, weight: .medium)) else { return nil }
        var rect = CGRect(origin: .zero, size: symbol.size)
        guard let source = symbol.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return symbol }
        let w = source.width, h = source.height
        var mask = [UInt8](repeating: 0, count: w * h * 4)
        let bounds = mask.withUnsafeMutableBytes { bytes -> CGRect? in
            guard let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            context.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
            var left = w, top = h, right = -1, bottom = -1
            for y in 0..<h {
                for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 16 {
                    left = min(left, x)
                    right = max(right, x)
                    top = min(top, y)
                    bottom = max(bottom, y)
                }
            }
            guard right >= left, bottom >= top else { return nil }
            return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        }
        guard let bounds, let cropped = source.cropping(to: bounds) else { return symbol }
        let result = NSImage(cgImage: cropped, size: bounds.size)
        result.isTemplate = true
        cache.setObject(result, forKey: name as NSString)
        return result
    }
}

/// A rounded, coloured tile holding a symbol, in the style of System Settings.
struct SettingsIconTile: View {
    var systemImage: String
    var tint: Color
    var size: CGFloat = 28

    // Match the parity of the tile and symbol so both share a pixel centre at 1× and 2×.
    private var glyphSize: CGFloat { size - 2 * (size * 0.16).rounded() }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.255, style: .continuous)
        shape
            .fill(tint.gradient)
            .overlay {
                shape.strokeBorder(.linearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .frame(width: size, height: size)
            .overlay {
                if let glyph = TileGlyph.image(systemImage) {
                    Image(nsImage: glyph).renderingMode(.template)
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(width: glyphSize, height: glyphSize)
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: systemImage).foregroundStyle(.white)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A settings page: a centred, width-limited grouped form that opens with the section's header.
struct SettingsPage<Content: View>: View {
    static var maximumContentWidth: CGFloat { 700 }

    var section: SettingsSection
    /// Set on pages whose settings belong to a profile, so the header can say which one.
    var profileName: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            Form {
                Section {
                    SettingsPageHeader(section: section, profileName: profileName)
                }
                content
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            // Margins, not a narrower form, so the scroll bar stays at the window's edge.
            .contentMargins(.horizontal, max(0, (proxy.size.width - Self.maximumContentWidth) / 2), for: .scrollContent)
        }
    }
}

private struct SettingsPageHeader: View {
    var section: SettingsSection
    var profileName: String?

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            SettingsIconTile(systemImage: section.symbolName, tint: section.tint, size: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(section.title)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(section.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let profileName {
                    Label("Saved in the \(profileName) profile", systemImage: SettingsSection.profiles.symbolName)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}

/// A switch with an optional line of explanation under its title.
struct SettingsToggle: View {
    var title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowText(title: title, detail: detail)
        }
    }
}

/// A row's title with an optional smaller explanation beneath it.
struct SettingsRowText: View {
    var title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A slider with its title and current value above it, and optional captions at each end.
struct SettingsSlider: View {
    var title: String
    var detail: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var valueLabel: String
    var minimumLabel: String? = nil
    var maximumLabel: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer()
                Text(valueLabel)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                if let minimumLabel {
                    Text(minimumLabel).font(.caption).foregroundStyle(.secondary)
                }
                // Snapping happens in the binding: a stepped slider draws a tick for every
                // step, which turns into a row of noise at fine steps.
                Slider(value: snapped, in: range)
                    .labelsHidden()
                    .accessibilityLabel(title)
                    .accessibilityValue(valueLabel)
                if let maximumLabel {
                    Text(maximumLabel).font(.caption).foregroundStyle(.secondary)
                }
            }

            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private var snapped: Binding<Double> {
        Binding {
            value
        } set: { newValue in
            let stepped = (newValue / step).rounded() * step
            value = min(max(stepped, range.lowerBound), range.upperBound)
        }
    }
}

/// A row with an icon tile, a title and explanation, and a control or status on the right.
struct SettingsRow<Accessory: View>: View {
    var title: String
    var detail: String? = nil
    var systemImage: String? = nil
    var tint: Color = .gray
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let systemImage {
                SettingsIconTile(systemImage: systemImage, tint: tint, size: 26)
            }
            SettingsRowText(title: title, detail: detail)
            Spacer(minLength: 12)
            accessory
        }
        .padding(.vertical, 2)
    }
}

/// A small coloured dot and a word: "On", "Paused", "Needs access".
struct SettingsStatusBadge: View {
    var title: String
    var tone: MacMenderStatusTone

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tone == .neutral ? Color.secondary.opacity(0.6) : tone.color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }
}

/// Explanatory text under a group, aligned with the group's leading edge.
struct SettingsFooter: View {
    var text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
    }
}

extension AppModel {
    /// A binding to one value in the active profile.
    func profileBinding<Value>(_ keyPath: WritableKeyPath<MacMenderProfile, Value>) -> Binding<Value> {
        Binding { [self] in
            activeProfile[keyPath: keyPath]
        } set: { [self] newValue in
            var profile = activeProfile
            profile[keyPath: keyPath] = newValue
            updateActiveProfile(profile)
        }
    }
}

/// One macOS permission: what it is for, whether it is allowed, and how to change that.
struct PermissionSettingsRow: View {
    var title: String
    var detail: String
    var systemImage: String
    var tint: Color
    var state: PermissionState
    var request: () -> Void
    var openSettings: () -> Void

    var body: some View {
        SettingsRow(title: title, detail: detail, systemImage: systemImage, tint: tint) {
            switch state {
            case .granted:
                SettingsStatusBadge(title: "Allowed", tone: .active)
            case .missing:
                SettingsStatusBadge(title: "Not allowed", tone: .attention)
                Button("Allow…", action: request)
                    .accessibilityLabel("Allow \(title)")
            case .unavailable:
                SettingsStatusBadge(title: "Unavailable", tone: .unavailable)
            }
            Button("Open Settings", action: openSettings)
                .controlSize(.small)
                .accessibilityLabel("Open \(title) settings")
        }
    }
}
