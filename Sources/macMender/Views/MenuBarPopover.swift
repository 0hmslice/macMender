import AppKit
import SwiftUI

struct MenuBarPopover: View {
    @ObservedObject var appModel: AppModel
    static let width: CGFloat = 380
    var openSettingsAction: () -> Void
    var closeAction: () -> Void
    @State var showStats = false
    @State private var expanded: Reading?
    @State private var sortMemory = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass
    private var isPaused: Bool { appModel.store.config.safeModeEnabled }

    var body: some View {
        ViewThatFits(in: .vertical) {
            controls.fixedSize(horizontal: false, vertical: true)
            ScrollView { controls }.scrollClipDisabled()
        }
        .frame(width: Self.width)
        .background(Color.black.opacity(0.01))
        .environment(\.colorScheme, .dark)
        .environment(\.controlPanelTint, appModel.store.config.appBehavior.glassTint ?? 0)
    }

    private var controls: some View {
        VStack(spacing: ControlPanelLayout.gap) {
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    tab("Controls", icon: "switch.2", stats: false)
                    tab("Stats", icon: "chart.xyaxis.line", stats: true)
                }.padding(4).controlPanelGlass(radius: 22, id: "tabs", in: glass)
                shortcut("Cleaning", icon: "sparkles", section: .cleaner)
                if showStats { shortcut("Customize Stats", icon: "slider.horizontal.3", section: .statistics) }
            }
            if showStats { StatsDashboard(stats: appModel.stats, expanded: $expanded, sortMemory: $sortMemory) }
            else { quickControls }
        }
    }

    private func tab(_ title: String, icon: String, stats: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { showStats = stats }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(showStats == stats ? Color.black : .white)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background {
                    if showStats == stats {
                        Capsule().fill(.white).matchedGeometryEffect(id: "activeTab", in: glass)
                    }
                }.contentShape(.capsule)
        }.buttonStyle(.plain).accessibilityAddTraits(showStats == stats ? .isSelected : [])
    }

    private func shortcut(_ name: String, icon: String, section: SettingsSection) -> some View {
        Button { openSettings(section: section) } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44).contentShape(.circle)
        }.buttonStyle(ControlPanelButtonStyle()).controlPanelGlass(radius: 22, id: name, in: glass)
            .help(name).accessibilityLabel(name)
    }

    private var quickControls: some View {
        VStack(spacing: ControlPanelLayout.gap) {
            HStack(spacing: ControlPanelLayout.gap) {
                actionTile("Launcher", .launcher, appModel.launcher.isEnabled ? appModel.launcher.launcherShortcut.displaySymbol : "Open") {
                    closeThen { appModel.launcher.show() }
                }
                actionTile("Clipboard", .clipboard, appModel.clipboard.isEnabled ? appModel.clipboard.shortcut.displaySymbol : "Turn on…") {
                    if appModel.clipboard.isEnabled {
                        closeThen { appModel.clipboard.show() }
                    } else {
                        openSettings(section: .clipboard)
                    }
                }
            }
            .disabled(isPaused)
            .opacity(isPaused ? 0.5 : 1)

            HStack(spacing: ControlPanelLayout.gap) {
                toggleTile("Dock Previews", SettingsSection.dockPreviews.symbolName, dockPreviewsBinding, row: 1)
                toggleTile("Window Switcher", SettingsSection.windowSwitcher.symbolName, windowSwitcherBinding, row: 1)
            }
            .disabled(isPaused)
            .opacity(isPaused ? 0.5 : 1)

            HStack(spacing: ControlPanelLayout.gap) {
                toggleTile("Three-Finger Tap", "hand.tap", threeFingerTapBinding, row: 2)
                toggleTile("Reverse Wheel", "arrow.up.arrow.down", externalMouseReverseBinding, row: 2)
            }
            .disabled(isPaused)
            .opacity(isPaused ? 0.5 : 1)

            arrangeRow
                .surface("arrange", row: 3, in: glass)
                .disabled(isPaused)
                .opacity(isPaused ? 0.5 : 1)

            keepAwakeRow
                .surface("awake", row: 4, in: glass)

            if appModel.shouldShowProfileSwitcher {
                Picker("Profile", selection: Binding(
                    get: { appModel.store.config.activeProfileID },
                    set: { appModel.setActiveProfile($0) }
                )) {
                    ForEach(appModel.store.config.profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                .padding(.horizontal, 18)
                .surface("profile", row: 5, in: glass)
            }

            footer
        }
    }

    private func actionTile(_ title: String, _ section: SettingsSection, _ caption: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            tileLabel(title, section.symbolName, caption, isOn: true, tint: section.tint)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .accessibilityLabel("Open \(title)")
        .surface(title, row: 0, in: glass)
    }

    private func toggleTile(_ title: String, _ icon: String, _ value: Binding<Bool>, row: Int) -> some View {
        Button { value.wrappedValue.toggle() } label: {
            tileLabel(title, icon, value.wrappedValue ? "On" : "Off", isOn: value.wrappedValue)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.wrappedValue ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { value.wrappedValue.toggle() }
        .surface(title, row: row, in: glass)
    }

    private func tileLabel(_ title: String, _ icon: String, _ caption: String, isOn: Bool, tint: Color = .accentColor) -> some View {
        HStack(spacing: 7) {
            ControlPanelDisc(symbolName: icon, isOn: isOn, tint: tint, diameter: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(caption).font(.system(size: 12)).controlPanelGlow(.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: ControlPanelLayout.cell, alignment: .leading)
        .contentShape(.capsule)
    }

    /// Places the window that was in front before the dropdown opened.
    private var arrangeRow: some View {
        HStack(spacing: 10) {
            Text("Arrange Window")
                .padding(.leading, 6)
                .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                arrangeButton("Left Half", WindowSnapAction.leftHalf.symbolName) { $0.triggerDirectSnap(.leftHalf) }
                arrangeButton("Right Half", WindowSnapAction.rightHalf.symbolName) { $0.triggerDirectSnap(.rightHalf) }
                arrangeButton("Fill Screen", "rectangle.inset.filled") { $0.triggerDirectSnap(.maximize) }
                arrangeButton("Put Back or Center", "arrow.uturn.backward") { $0.triggerDirectRestoreOrCenter() }
            }
        }
        .padding(.horizontal, 14)
    }

    private func arrangeButton(_ title: String, _ systemImage: String, action: @escaping (LauncherService) -> Void) -> some View {
        Button {
            closeThen { action(appModel.launcher) }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.25), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .help(title)
        .accessibilityLabel(title)
    }

    private func closeThen(_ action: @escaping @MainActor () -> Void) {
        closeAction()
        DispatchQueue.main.async(execute: action)
    }

    private var keepAwakeRow: some View {
        let session = appModel.keepAwake.session

        return HStack(spacing: 10) {
            ControlPanelDisc(symbolName: session == nil ? "cup.and.saucer" : "cup.and.saucer.fill", isOn: session != nil, diameter: 36)

            VStack(alignment: .leading, spacing: 1) {
                Text("Keep Awake")
                    .font(.system(size: 13, weight: .semibold))
                Text(keepAwakeStatus(session))
                    .font(.system(size: 12))
                    .controlPanelGlow(.secondaryText)
            }

            Spacer(minLength: 8)

            if session != nil {
                Button("Stop", action: appModel.keepAwake.stop)
                    .buttonBorderShape(.capsule)
            } else {
                Menu("Start") {
                    ForEach(KeepAwakeDuration.allCases) { duration in
                        Button(duration.title) {
                            appModel.keepAwake.start(duration: duration, keepDisplayAwake: false)
                        }
                    }
                    Divider()
                    Button("More Options…") { openSettings(section: .keepAwake) }
                }
                .buttonBorderShape(.capsule)
                .fixedSize()
                .disabled(isPaused)
                .accessibilityLabel("Start a Keep Awake session")
            }
        }
        .padding(.horizontal, 14)
    }

    private func keepAwakeStatus(_ session: KeepAwakeSession?) -> String {
        guard let session else { return "Your Mac sleeps as usual" }
        return session.endsAt.map { "Awake until \($0.formatted(date: .omitted, time: .shortened))" } ?? "Awake until you stop it"
    }

    private var footer: some View {
        HStack(spacing: ControlPanelLayout.gap) {
            footerButton("Settings", icon: "gearshape") { openSettings(section: appModel.selectedSection) }
                .accessibilityHint("Opens the macMender window")
            if isPaused {
                footerButton("Resume", icon: "play.fill") { appModel.toggleSafeMode() }
            } else if appModel.permissions.accessibility != .granted {
                footerButton("Allow…", icon: "accessibility") { openSettings(section: .privacy) }
                    .accessibilityHint("Opens Privacy settings to allow Accessibility access")
            }
            footerButton("Quit", icon: "power") { NSApp.terminate(nil) }
                .accessibilityLabel("Quit macMender")
        }
        .modifier(ControlPanelRowEntrance(row: appModel.shouldShowProfileSwitcher ? 6 : 5))
    }

    private func footerButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 13, weight: .medium))
            .frame(minWidth: 98, maxWidth: .infinity, minHeight: 34)
            .contentShape(.capsule)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .controlPanelGlass(radius: 17, id: title, in: glass)
    }

    private var threeFingerTapBinding: Binding<Bool> {
        Binding {
            appModel.activeProfile.isThreeFingerTapEnabled
        } set: { isEnabled in
            appModel.setThreeFingerTapEnabled(isEnabled)
        }
    }

    private var externalMouseReverseBinding: Binding<Bool> {
        Binding {
            appModel.isExternalMouseReverseScrollingEnabled
        } set: { isEnabled in
            appModel.setExternalMouseReverseScrollingEnabled(isEnabled)
        }
    }

    private var dockPreviewsBinding: Binding<Bool> {
        Binding {
            appModel.activeProfile.dockPreviews.enabled
        } set: { isEnabled in
            appModel.setDockPreviewsEnabled(isEnabled)
        }
    }

    private var windowSwitcherBinding: Binding<Bool> {
        Binding {
            appModel.activeProfile.windowSwitcher.enabled
        } set: { isEnabled in
            appModel.setWindowSwitcherEnabled(isEnabled)
        }
    }

    private func openSettings(section: SettingsSection) {
        appModel.requestMainWindow(section: section)
        closeAction()

        DispatchQueue.main.async { openSettingsAction() }
    }
}

private extension View {
    func surface(_ id: String, row: Int, in glass: Namespace.ID) -> some View {
        shadow(color: .black.opacity(0.28), radius: 1.5, y: 0.5)
            .frame(maxWidth: .infinity, minHeight: ControlPanelLayout.cell)
            .controlPanelGlass(radius: ControlPanelLayout.cell / 2, id: id, in: glass)
            .modifier(ControlPanelRowEntrance(row: row))
    }
}
