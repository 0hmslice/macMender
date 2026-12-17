import SwiftUI

/// The moving picture at the top of each page of the tour, made from macMender's own controls on a
/// colourful background, so it looks like the thing it describes.
struct OnboardingStage: View {
    var step: OnboardingStep
    var settings: StatusIconSettings
    var launcherShortcut: String
    @ObservedObject var capture: QuickCapture
    @ObservedObject var stats: MacStats

    /// Counts up while the page is open. Each illustration shows two or three moments in turn.
    @State private var moment = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        illustration
            .frame(maxWidth: .infinity)
            .frame(height: step == .finish ? 176 : 244)
            .background { OnboardingBackdrop(colors: step.colors, shifted: moment % 2 == 1) }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            // The backdrop is the same in both appearances, so what sits on it is too.
            .environment(\.colorScheme, .dark)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: reduceMotion) {
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.8))
                    guard !Task.isCancelled else { return }
                    withAnimation(.smooth(duration: 0.55)) { moment += 1 }
                }
            }
    }

    @ViewBuilder
    private var illustration: some View {
        switch step {
        case .welcome: WelcomeIllustration(moment: moment)
        case .windows: WindowsIllustration(moment: moment)
        case .menuBar: MenuBarIllustration(moment: moment, settings: settings)
        case .keyboard: KeyboardIllustration(moment: moment, launcherShortcut: launcherShortcut)
        case .capture: CaptureScene(moment: moment, capture: capture)
        case .statistics: StatsScene(moment: moment, layout: stats.layout)
        case .cleaning: CleaningScene(moment: moment)
        case .input: InputIllustration(moment: moment)
        case .finish: FinishIllustration()
        case .permissions: EmptyView()
        }
    }
}

private extension OnboardingStep {
    var colors: [Color] {
        switch self {
        case .welcome: [.indigo, .blue, .pink, .orange]
        case .windows: [.purple, .indigo, .pink, .blue]
        case .menuBar: [.teal, .blue, .green, .indigo]
        case .keyboard: [.pink, .orange, .purple, .red]
        case .capture: [.indigo, .cyan, .pink, .purple]
        case .statistics: [.indigo, .blue, .mint, .cyan]
        case .cleaning: [.teal, .mint, .blue, .indigo]
        case .input: [.orange, .pink, .yellow, .purple]
        case .permissions, .finish: [.blue, .teal, .indigo, .green]
        }
    }
}

private struct OnboardingBackdrop: View {
    var colors: [Color]
    var shifted: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let spots: [(x: CGFloat, y: CGFloat)] = [(0.1, 0.1), (0.55, 1.1), (0.95, 0.15)]
            ZStack {
                colors[0].brightness(-0.12)
                ForEach(spots.indices, id: \.self) { index in
                    Circle()
                        .fill(colors[index + 1].gradient)
                        .frame(width: size.width * 0.5)
                        .position(x: size.width * spots[index].x, y: size.height * spots[index].y)
                        .blur(radius: 60)
                        .offset(x: shifted ? (index == 2 ? -46 : 32) : 0, y: shifted ? (index == 1 ? -24 : 20) : 0)
                        .animation(.easeInOut(duration: 1.8), value: shifted)
                }
            }
        }
    }
}

// MARK: - Pages

private struct WelcomeIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false
    var moment: Int
    private let sections: [SettingsSection] = [.dockPreviews, .statistics, .launcher, .quickCapture, .clipboard, .cleaner]

    var body: some View {
        ZStack {
            ForEach(sections.indices, id: \.self) { index in
                let side: CGFloat = index < 3 ? -1 : 1
                let row = CGFloat(index % 3)
                let isLifted = moment % sections.count == index
                Image(systemName: sections[index].symbolName)
                    .font(.system(size: 21, weight: .medium))
                    .frame(width: 54, height: 54)
                    .macMenderGlassSurface(radius: 27, bordered: false)
                    .scaleEffect(arrived ? (isLifted ? 1.14 : 1) : 0.35)
                    .rotationEffect(.degrees(arrived ? 0 : side * 28))
                    .offset(x: arrived ? side * (row == 1 ? 210 : 128) : 0, y: arrived ? (row - 1) * 66 : 0)
                    .animation(reduced ? nil : .spring(duration: 0.82, bounce: 0.28).delay(Double(index % 3) * 0.09), value: arrived)
            }
            TourAppIcon(side: 128)
                .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
                .scaleEffect(arrived ? 1 : 0.74)
                .animation(reduced ? nil : .spring(duration: 0.7, bounce: 0.35), value: arrived)
        }.onAppear { arrived = true }
    }
}

private struct WindowsIllustration: View {
    var moment: Int

    private static let icons = ["Notes", "Calendar", "Photos", "Music"].map {
        NSWorkspace.shared.icon(forFile: "/System/Applications/\($0).app")
    }
    private static let tints: [Color] = [.yellow, .red, .teal, .pink]

    private var hovered: Int { moment % Self.icons.count }
    private var selected: Int { moment % 3 }

    var body: some View {
        HStack(spacing: 28) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    SampleWindow(tint: Self.tints[hovered], isSelected: true)
                    if hovered.isMultiple(of: 2) { SampleWindow(tint: Self.tints[hovered]) }
                }
                .padding(9)
                .macMenderGlassSurface(radius: 18, bordered: false)
                .offset(x: (CGFloat(hovered) - 1.5) * 46)

                HStack(spacing: 8) {
                    ForEach(Self.icons.indices, id: \.self) { index in
                        Image(nsImage: Self.icons[index])
                            .resizable()
                            .frame(width: 38, height: 38)
                            .scaleEffect(hovered == index ? 1.2 : 1, anchor: .bottom)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .macMenderGlassSurface(radius: 18, bordered: false)
            }
            .frame(width: 300)

            VStack(spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(0..<3) { index in
                        SampleWindow(tint: Self.tints[index + 1], isSelected: index == selected, width: 72)
                    }
                }
                .padding(10)
                .macMenderGlassSurface(radius: 18, bordered: false)
                HStack(spacing: 8) {
                    KeyCap("⌥")
                    KeyCap("Tab", isPressed: moment.isMultiple(of: 2))
                }
            }
        }
    }
}

private struct MenuBarIllustration: View {
    var moment: Int
    var settings: StatusIconSettings

    private var isCompact: Bool { !moment.isMultiple(of: 3) }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(isCompact ? "Compact" : "macOS")
                    .font(.system(size: 12, weight: .semibold))
                    .contentTransition(.opacity)
                Spacer()
                Image(nsImage: StatusIconRenderer.image(for: content))
                    .renderingMode(.template)
                Image(systemName: "switch.2").font(.system(size: 14))
                Text("9:41").font(.system(size: 13, weight: .medium)).monospacedDigit()
            }
            .padding(.horizontal, 16)
            .frame(height: 32)
            .macMenderGlassSurface(radius: 16, bordered: false)

            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 10) {
                    ControlPanelAppVolume(app: sample("Music", volume: isCompact ? 0.35 : 0.8)) { _ in }
                    ControlPanelAppVolume(app: sample("FaceTime", volume: 1)) { _ in }
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .macMenderGlassSurface(radius: 24, bordered: false)

                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        tile(title: "Wi-Fi", subtitle: "Connected", symbolName: "wifi", isOn: true)
                        tile(title: "Bluetooth", subtitle: "On", symbolName: ControlPanelIcon.bluetooth, isOn: true)
                    }
                    HStack(spacing: 12) {
                        button("circle.lefthalf.filled", isOn: true, tint: .black)
                        button("sun.horizon.fill", isOn: isCompact, tint: .orange)
                        button("mic.fill")
                        button("camera.viewfinder")
                    }
                }
                .frame(width: ControlPanelLayout.width)
                .scaleEffect(0.86, anchor: .top)
                .frame(width: ControlPanelLayout.width * 0.86, height: 128, alignment: .top)
            }
        }
        .padding(.horizontal, 24)
    }

    private var content: StatusIconContent {
        var sample = StatusIconSettings.default
        sample.spacing = isCompact ? settings.spacing : StatusIconSettings.spacingRange.upperBound
        return StatusIconContent(
            wifi: .connected(bars: 3),
            sound: SoundStatus(volume: 0.6),
            battery: BatteryStatus(percentage: 80, isCharging: false, isPluggedIn: false, isLowPowerMode: false),
            settings: sample
        )
    }

    private func sample(_ name: String, volume: Double) -> AppVolume {
        AppVolume(id: name, name: name, icon: NSWorkspace.shared.icon(forFile: "/System/Applications/\(name).app"), volume: volume)
    }

    private func tile(title: String, subtitle: String, symbolName: String, isOn: Bool) -> some View {
        ControlPanelTile(state: ControlPanelState(title: title, subtitle: subtitle, symbolName: symbolName, isOn: isOn)) {}
            .frame(height: ControlPanelLayout.cell)
            .macMenderGlassSurface(radius: ControlPanelLayout.cell / 2, bordered: false)
    }

    private func button(_ symbolName: String, isOn: Bool = false, tint: Color = .primary) -> some View {
        ControlPanelButton(state: ControlPanelState(title: "", symbolName: symbolName, isOn: isOn, tint: tint)) {}
            .macMenderGlassSurface(radius: ControlPanelLayout.cell / 2, bordered: false)
    }
}

private struct KeyboardIllustration: View {
    var moment: Int
    var launcherShortcut: String

    private var phase: Int { moment % 3 }

    var body: some View {
        HStack(spacing: 32) {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        Text(["cal", "18 × 24", "music"][phase])
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 17))
                    HStack(spacing: 9) {
                        if phase == 1 {
                            Image(systemName: "equal.circle.fill").font(.system(size: 21)).frame(width: 24, height: 24)
                            Text("432").fontWeight(.semibold)
                        } else {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: "/System/Applications/\(phase == 0 ? "Calendar" : "Music").app"))
                                .resizable()
                                .frame(width: 24, height: 24)
                            Text(phase == 0 ? "Calendar" : "Music").fontWeight(.medium)
                        }
                        Spacer(minLength: 0)
                        Text("↩").foregroundStyle(.secondary)
                    }
                    .font(.system(size: 14))
                    .padding(8)
                    .background(.primary.opacity(0.12), in: .rect(cornerRadius: 10, style: .continuous))
                }
                .padding(14)
                .frame(width: 262)
                .macMenderGlassSurface(radius: 22, bordered: false)
                HStack(spacing: 8) {
                    ForEach(launcherShortcut.split(separator: " ").map(String.init), id: \.self) { KeyCap($0) }
                }
            }

            VStack(spacing: 14) {
                SampleWindow(tint: .orange, width: phase == 2 ? 186 : 91, height: 102)
                    .frame(width: 186, alignment: phase == 1 ? .trailing : .leading)
                    .padding(7)
                    .macMenderGlassSurface(radius: 16, bordered: false)
                HStack(spacing: 8) {
                    KeyCap("⌃")
                    KeyCap("⌥")
                    KeyCap(["←", "→", "↑"][phase], isPressed: true)
                }
            }
        }
    }
}

private struct InputIllustration: View {
    var moment: Int

    private var isTapping: Bool { moment.isMultiple(of: 2) }

    var body: some View {
        HStack(spacing: 44) {
            HStack(spacing: 14) {
                ForEach(0..<3) { index in
                    Circle()
                        .fill(.white.opacity(isTapping ? 0.95 : 0.4))
                        .frame(width: 24, height: 24)
                        .scaleEffect(isTapping ? 0.86 : 1)
                        .offset(y: index == 1 ? -12 : 0)
                }
            }
            .frame(width: 204, height: 136)
            .macMenderGlassSurface(radius: 22, bordered: false)

            Capsule()
                .fill(.white.opacity(0.9))
                .frame(width: 8, height: 26)
                .offset(y: isTapping ? -26 : -10)
                .frame(width: 88, height: 144)
                .macMenderGlassSurface(radius: 44, bordered: false)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(0..<5) { index in
                    Capsule()
                        .fill(.white.opacity(index.isMultiple(of: 2) ? 0.85 : 0.45))
                        .frame(width: index.isMultiple(of: 2) ? 118 : 84, height: 9)
                }
            }
            .offset(y: isTapping ? -14 : 14)
            .frame(width: 154, height: 136)
            .clipped()
            .macMenderGlassSurface(radius: 22, bordered: false)
        }
    }
}

private struct FinishIllustration: View {
    @State private var isShown = false

    var body: some View {
        TourAppIcon(side: 120)
            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "checkmark")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(.green.gradient, in: .circle)
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                    .offset(x: 14, y: 10)
                    .scaleEffect(isShown ? 1 : 0.4)
                    .opacity(isShown ? 1 : 0)
            }
            .onAppear {
                withAnimation(.bouncy(duration: 0.5).delay(0.25)) { isShown = true }
            }
    }
}

// MARK: - Pieces

/// A window with nothing personal in it.
private struct SampleWindow: View {
    var tint: Color
    var isSelected = false
    var width: CGFloat = 92
    var height: CGFloat = 62

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 5, height: 5) }
            }
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(tint.gradient)
            Capsule().fill(.black.opacity(0.18)).frame(width: width * 0.6, height: 4)
            Capsule().fill(.black.opacity(0.1)).frame(width: width * 0.4, height: 4)
        }
        .padding(6)
        .frame(width: width, height: height)
        .background(.white.opacity(0.95), in: .rect(cornerRadius: 8, style: .continuous))
        .padding(3)
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(.white, lineWidth: 2)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

private struct KeyCap: View {
    var label: String
    var isPressed = false

    init(_ label: String, isPressed: Bool = false) {
        self.label = label
        self.isPressed = isPressed
    }

    var body: some View {
        Text(label)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .padding(.horizontal, 12)
            .frame(minWidth: 38, minHeight: 34)
            .macMenderGlassSurface(radius: 10, tint: isPressed ? .white.opacity(0.35) : nil)
            .scaleEffect(isPressed ? 0.94 : 1)
    }
}
