import SwiftUI

/// A capsule with a disc that switches the feature. Clicking the text opens its details.
struct ControlPanelTile: View {
    var state: ControlPanelState
    var showDetails: () -> Void

    private var action: () -> Void { state.action ?? showDetails }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                ControlPanelDisc(
                    symbolName: state.symbolName, symbolValue: state.symbolValue, isOn: state.isOn, tint: state.tint, diameter: 36
                )
                .padding(.leading, 14)
                .padding(.trailing, 7)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .accessibilityLabel(state.title)
            .accessibilityValue(state.spokenValue)

            Button(action: state.showsDetails ? showDetails : action) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.headline ?? state.title).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Text(state.subtitle).font(.system(size: 12)).controlPanelGlow(.secondaryText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(state.title) details")
            // The disc already does this when there are no details to show.
            .accessibilityHidden(!state.showsDetails)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .opacity(state.isEnabled ? 1 : 0.4)
        .disabled(!state.isEnabled)
        .help(state.help ?? "\(state.title): \(state.spokenValue)")
    }
}

/// A round button that turns white, with a coloured icon, while it is on.
struct ControlPanelButton: View {
    var state: ControlPanelState
    var showDetails: () -> Void

    var body: some View {
        Button(action: state.action ?? showDetails) {
            ControlPanelIcon(symbolName: state.symbolName, symbolValue: state.symbolValue, size: 22)
                .foregroundStyle(state.isOn ? state.tint : .white)
                .opacity(state.isEnabled ? 1 : 0.35)
                .frame(width: ControlPanelLayout.cell, height: ControlPanelLayout.cell)
                .background(.white.opacity(state.isOn ? 1 : 0), in: .circle)
                .contentShape(.circle)
                .animation(.easeOut(duration: 0.15), value: state.isOn)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .disabled(!state.isEnabled)
        .help(state.help ?? "\(state.title): \(state.spokenValue)")
        .accessibilityLabel(state.title)
        .accessibilityValue(state.spokenValue)
    }
}

/// An icon in a circle that turns white, with a coloured icon, while it is on.
struct ControlPanelDisc: View {
    var symbolName: String
    var symbolValue: Double = 1
    var isOn: Bool
    var tint: Color = .accentColor
    var diameter: CGFloat

    var body: some View {
        ControlPanelIcon(symbolName: symbolName, symbolValue: symbolValue, size: diameter * 0.42)
            .foregroundStyle(isOn ? tint : .white)
            .frame(width: diameter, height: diameter)
            .background(.white.opacity(isOn ? 1 : 0.25), in: .circle)
            .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

/// An SF Symbol, or the Bluetooth rune, which SF Symbols does not have.
struct ControlPanelIcon: View {
    nonisolated static let bluetooth = "bluetooth"

    var symbolName: String
    var symbolValue: Double = 1
    var size: CGFloat

    var body: some View {
        Group {
            if symbolName == Self.bluetooth {
                BluetoothRune()
                    .stroke(style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.57, height: size)
            } else {
                Image(systemName: symbolName, variableValue: symbolValue)
                    .font(.system(size: size, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct BluetoothRune: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(x: CGFloat, y: CGFloat)] = [(0, 0.27), (1, 0.73), (0.5, 1), (0.5, 0), (1, 0.27), (0, 0.73)]
        var path = Path()
        path.addLines(points.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) })
        return path
    }
}

/// A small button that sits under the controls.
struct ControlPanelPill: View {
    static let height: CGFloat = 24

    var title: String
    var action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .controlPanelGlow(.secondaryText)
                .padding(.horizontal, 10)
                .frame(height: Self.height)
                .contentShape(.capsule)
        }
        .buttonStyle(ControlPanelButtonStyle())
    }
}

/// A titled level between two icons, with room for a button at the end.
struct ControlPanelSlider: View {
    struct Action {
        var title: String
        var symbolName = ""
        var perform: () -> Void
    }

    var title: String
    var value: Binding<Double>?
    var unavailableText = ""
    var minimumSymbol: String
    var maximumSymbol: String
    var minimumAction: Action?
    var accessory: Action?

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let accessory {
                Button(action: accessory.perform) {
                    HStack(spacing: 3) {
                        Text(title)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 9, weight: .bold))
                            .controlPanelGlow(.secondaryText)
                            .opacity(isHovered ? 1 : 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(ControlPanelButtonStyle())
                .help(accessory.title)
                // The button at the end does the same.
                .accessibilityHidden(true)
            } else {
                Text(title)
            }
            HStack(spacing: 10) {
                if let value {
                    ControlPanelLevel(
                        title: title, value: value, minimumSymbol: minimumSymbol,
                        maximumSymbol: maximumSymbol, minimumAction: minimumAction
                    )
                } else {
                    Text(unavailableText)
                        .font(.system(size: 12, weight: .regular))
                        .controlPanelGlow(.secondaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let accessory {
                    Button(action: accessory.perform) {
                        ControlPanelDisc(symbolName: accessory.symbolName, isOn: false, diameter: 26)
                            .contentShape(.circle)
                    }
                    .buttonStyle(ControlPanelButtonStyle())
                    .help(accessory.title)
                    .accessibilityLabel(accessory.title)
                }
            }
            .frame(height: 26)
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.top, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: ControlPanelLayout.cell)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}

struct ControlPanelLevel: View {
    var title: String
    var value: Binding<Double>
    var minimumSymbol: String
    var maximumSymbol: String
    var minimumAction: ControlPanelSlider.Action?

    var body: some View {
        HStack(spacing: 6) {
            if let minimumAction {
                Button(action: minimumAction.perform) { minimumIcon.contentShape(.rect) }
                    .buttonStyle(ControlPanelButtonStyle())
                    .help(minimumAction.title)
                    .accessibilityLabel(minimumAction.title)
            } else {
                minimumIcon.accessibilityHidden(true)
            }
            ControlPanelTrack(title: title, value: value)
            Image(systemName: maximumSymbol).frame(width: 20).accessibilityHidden(true)
        }
        .font(.system(size: 13, weight: .regular))
        .foregroundStyle(.white)
    }

    private var minimumIcon: some View {
        Image(systemName: minimumSymbol)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 16, height: 18, alignment: .leading)
    }
}

/// Dims while it is held down; the glass around it supplies the rest of the feedback.
struct ControlPanelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
