import AppKit
import SwiftUI

/// The first-run tour: what macMender does, a page at a time, with the switches for what each page
/// shows, then the permissions those features need.
struct OnboardingView: View {
    @ObservedObject var appModel: AppModel
    @State private var step = OnboardingStep.initial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let contentWidth: CGFloat = 680
    private var appName: String { AppIdentity.displayName }
    /// Seen again from General settings, when there is nothing left to set up.
    private var isRevisiting: Bool { appModel.store.config.hasCompletedOnboarding }

    var body: some View {
        VStack(spacing: 0) {
            page
                .id(step)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            appModel.permissions.refresh()
            updatePolling(for: step)
        }
        .onDisappear {
            appModel.permissions.stopOnboardingPermissionPolling()
            PermissionCoPilotController.shared.dismiss()
        }
        .onChange(of: step) { _, newStep in
            appModel.permissions.refresh()
            updatePolling(for: newStep)
            if newStep != .permissions { PermissionCoPilotController.shared.dismiss() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appModel.permissions.refresh()
        }
    }

    private func show(_ newStep: OnboardingStep) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { step = newStep }
    }

    private func updatePolling(for step: OnboardingStep) {
        if step == .permissions {
            appModel.permissions.startOnboardingPermissionPolling()
        } else {
            appModel.permissions.stopOnboardingPermissionPolling()
        }
    }

    // MARK: Page

    private var page: some View {
        VStack(spacing: 0) {
            if step.hasStage {
                OnboardingStage(
                    step: step,
                    settings: appModel.store.config.appBehavior.statusIcons,
                    launcherShortcut: appModel.launcher.launcherShortcut.displaySymbol,
                    capture: appModel.capture, stats: appModel.stats
                )
                    .frame(maxWidth: Self.contentWidth)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }
            VStack(spacing: 6) {
                Text(step.title(appName: appName))
                    .font(.system(size: 28, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(step.subtitle(appName: appName))
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.top, 18)

            GeometryReader { proxy in
                Form { stepContent }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .contentMargins(.horizontal, max(0, (proxy.size.width - Self.contentWidth) / 2), for: .scrollContent)
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome: welcomeStep
        case .windows: windowsStep
        case .menuBar: menuBarStep
        case .keyboard: keyboardStep
        case .capture: TourCaptureOptions(capture: appModel.capture)
        case .statistics: TourStatsOptions(stats: appModel.stats)
        case .cleaning: TourCleaningOptions(cleaner: appModel.cleaner)
        case .input: inputStep
        case .permissions: permissionsStep
        case .finish: finishStep
        }
    }

    private var welcomeStep: some View {
        Section {
            point("Everything is optional", "Choose features as you go. Use the dots below to jump to any chapter.", "switch.2", .blue)
            point("No tracking", "Free and open source, with no account and no analytics.", "lock.fill", .green)
            point("Light on your Mac", "Turn off helpers you don’t use in Overview.", "leaf.fill", .mint)
        }
    }

    private var windowsStep: some View {
        Section {
            SettingsToggle(
                "Dock Previews",
                detail: "Rest the pointer on a Dock icon to see its windows. Click one to switch, or close it right there.",
                isOn: appModel.profileBinding(\.dockPreviews.enabled)
            )
            SettingsToggle(
                "Window Switcher",
                detail: "Hold ⌥ and press Tab to move between windows, not just apps.",
                isOn: appModel.profileBinding(\.windowSwitcher.enabled)
            )
        }
    }

    @ViewBuilder
    private var menuBarStep: some View {
        let icons = appModel.store.config.appBehavior.statusIcons
        Section {
            SettingsToggle(
                "Compact status icons",
                detail: icons.isEnabled
                    ? "They are in your menu bar now. Click them to open the panel."
                    : "Wi-Fi, sound, and battery in one tidy group that opens a panel of controls.",
                isOn: Binding(
                    get: { icons.isEnabled },
                    set: { isOn in
                        var icons = icons
                        icons.isEnabled = isOn
                        appModel.setStatusIcons(icons)
                    }
                )
            )
            if icons.isEnabled { AppleIconsReminder(modules: icons.modules) }
        } footer: {
            SettingsFooter("In the panel, the Sound control opens a volume slider for each app that is playing. Edit Controls lets you add, remove, resize, and rearrange everything.")
        }
    }

    private var keyboardStep: some View {
        Section {
            SettingsToggle(
                "Launcher & Window Snapping",
                detail: "Open apps and do sums with \(appModel.launcher.launcherShortcut.displaySymbol). Place windows with ⌃⌥ and the arrow keys.",
                isOn: Binding(
                    get: { appModel.launcher.isEnabled },
                    set: {
                        appModel.launcher.isEnabled = $0
                        appModel.launcher.directSnapHotkeysEnabled = $0
                    }
                )
            )
            SettingsToggle(
                "Clipboard History",
                detail: "Press \(appModel.clipboard.shortcut.displaySymbol) to search copied text, images and files. Pin favourites to keep them handy.",
                isOn: Binding(get: { appModel.clipboard.isEnabled }, set: { appModel.clipboard.isEnabled = $0 })
            )

        }
    }

    private var inputStep: some View {
        Section {
            SettingsToggle(
                "Three-finger tap to middle-click",
                detail: "Open links in new tabs, and close tabs, from the trackpad.",
                isOn: Binding(
                    get: { appModel.activeProfile.isThreeFingerTapEnabled },
                    set: { appModel.setThreeFingerTapEnabled($0) }
                )
            )
            SettingsToggle(
                "Smooth mouse wheel",
                detail: "Gives a wheel mouse the glide of a trackpad.",
                isOn: smoothScrollingBinding
            )
            SettingsToggle(
                "Reverse the mouse wheel",
                detail: "Scrolls a mouse the traditional way while the trackpad stays natural.",
                isOn: Binding(
                    get: { appModel.isExternalMouseReverseScrollingEnabled },
                    set: { appModel.setExternalMouseReverseScrollingEnabled($0) }
                )
            )
        }
    }

    @ViewBuilder
    private var permissionsStep: some View {
        Section {
            SettingsRow(
                title: AppIdentity.accessibilityPermissionTitle,
                detail: "Required. Lets \(appName) see Dock icons, switch and snap windows, auto-paste from Clipboard History, and handle scrolling.",
                systemImage: AppIdentity.usesProtectionOverrideUI ? "shield.lefthalf.filled.badge.checkmark" : "accessibility",
                tint: .blue
            ) {
                if appModel.permissions.accessibility == .granted {
                    SettingsStatusBadge(title: "Allowed", tone: .active)
                } else {
                    Button("Set Up Access") {
                        startGuidedPermissionSetup()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                }
            }

            if appModel.permissions.accessibility != .granted {
                PermissionOnboardingGuide(
                    openSettingsAction: {
                        startGuidedPermissionSetup()
                    }
                )
            }
        } header: {
            Text("Required Permission")
        } footer: {
            HStack {
                Text(
                    appModel.permissions.accessibility == .granted
                        ? "\(AppIdentity.accessibilityPermissionTitle) is allowed — you're ready to continue."
                        : "Status updates automatically the moment you allow \(appName) in System Settings."
                )
                    .font(.callout)
                    .foregroundStyle(appModel.permissions.accessibility == .granted ? .green : .secondary)
                Spacer()
                Button("Check Again") { appModel.permissions.refresh() }
                    .controlSize(.small)
            }
        }

        Section {
            PermissionSettingsRow(
                title: "Screen Recording",
                detail: "Needed for Quick Capture and live window thumbnails. Window switching still works with app icons.",
                systemImage: "rectangle.on.rectangle",
                tint: .purple,
                state: appModel.permissions.screenRecording,
                request: appModel.permissions.requestScreenRecording,
                openSettings: appModel.permissions.openScreenRecordingSettings
            )
        } header: {
            Text("Optional Permission")
        } footer: {
            SettingsFooter("macOS asks separately, and only when you first use them, for app volumes, the name of your Wi-Fi network, connecting Bluetooth devices and scanning Downloads for installers.")
        }
    }

    @ViewBuilder
    private var finishStep: some View {
        if appModel.permissions.needsAttention {
            Section {
                SettingsRow(
                    title: "\(AppIdentity.accessibilityPermissionTitle) is not allowed yet",
                    detail: "Previews, window switching, and snapping stay off until it is. You can also do this later in Privacy.",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                ) {
                    Button("Go Back") { show(.permissions) }
                }
            }
        }

        Section("Try These First") {
            if appModel.activeProfile.dockPreviews.enabled {
                tip("Rest the pointer on a Dock icon", "Its windows appear above it.", .dockPreviews)
            }
            if appModel.activeProfile.windowSwitcher.enabled {
                tip("Hold ⌥ and press Tab", "Release ⌥ to switch to the window you stopped on.", .windowSwitcher)
            }
            if appModel.store.config.appBehavior.statusIcons.isEnabled {
                tip("Click the status icons in the menu bar", "Or scroll on the speaker to change the volume.", .menuBarSpacing)
            }
            if appModel.launcher.isEnabled {
                tip("Press \(appModel.launcher.launcherShortcut.displaySymbol)", "Type an app's name, or a sum.", .launcher)
            }
            if appModel.clipboard.isEnabled {
                tip("Press \(appModel.clipboard.shortcut.displaySymbol)", "Choose something you copied earlier to paste it.", .clipboard)
            }
            if appModel.activeProfile.isThreeFingerTapEnabled {
                tip("Tap a link with three fingers", "It opens in a new tab.", .input)
            }
            if appModel.capture.enabled {
                tip("Press \(appModel.capture.shortcut.displaySymbol)", "Review the snip, then press Return to \(appModel.capture.destination.action.lowercased()) or Escape to cancel.", .quickCapture)
            }
            if appModel.stats.layout.enabled {
                tip("Click a menu bar reading", "See activity and choose which details appear in System Stats.", .statistics)
            }
            tip("Keep a long task running", "Start a timed Keep Awake session from Quick Controls.", .keepAwake)
            tip("Make room for your work", "Adjust the Dock’s size and hiding behaviour.", .dockSettings)
            tip("Set up another workspace", "Create a profile to keep different window, Dock and input settings.", .profiles)
            tip("Review your storage", "Check Mole’s scan results and reveal items in Finder.", .cleaner)
        }

        Section {
            SettingsToggle(
                "Open \(appName) at login",
                detail: "So it is ready whenever you use your Mac.",
                isOn: Binding(
                    get: { appModel.loginItems.launchAtLogin },
                    set: { appModel.loginItems.setLaunchAtLogin($0) }
                )
            )
            .disabled(!appModel.loginItems.canManageLaunchAtLogin)
        }
    }

    private func startGuidedPermissionSetup() {
        appModel.permissions.requestAccessibility()
        appModel.permissions.openAccessibilitySettings()
        PermissionCoPilotController.shared.show(
            permissions: appModel.permissions,
            onReopenSettings: {
                appModel.permissions.openAccessibilitySettings()
            },
            onGranted: {
                appModel.activateApp()
                _ = appModel.focusPreferencesWindow()
                if step == .permissions {
                    show(.finish)
                }
            }
        )
    }

    private func tip(_ title: String, _ detail: String, _ section: SettingsSection) -> some View {
        Button {
            appModel.completeOnboarding()
            appModel.selectedSection = section
        } label: {
            HStack {
                point(title, detail, section.symbolName, section.tint)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }.contentShape(.rect)
        }.buttonStyle(.plain).help("Finish and open " + section.title)
    }

    private func point(_ title: String, _ detail: String, _ symbolName: String, _ tint: Color) -> some View {
        SettingsRow(title: title, detail: detail, systemImage: symbolName, tint: tint) { EmptyView() }
    }

    private var smoothScrollingBinding: Binding<Bool> {
        Binding {
            let scroll = appModel.activeProfile.scroll
            return scroll.verticalSmoothingEnabled || scroll.horizontalSmoothingEnabled
        } set: { isOn in
            var profile = appModel.activeProfile
            profile.scroll.applyPreset(isOn ? .balanced : .off)
            appModel.updateActiveProfile(profile)
        }
    }

    // MARK: Footer

    private var footer: some View {
        ZStack {
            HStack(spacing: 0) {
                ForEach(OnboardingStep.allCases) { candidate in
                    Button { show(candidate) } label: {
                        Capsule()
                            .fill(candidate == step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: candidate == step ? 20 : 7, height: 7)
                            .frame(width: candidate == step ? 30 : 20, height: 32).contentShape(.rect)
                    }
                    .buttonStyle(.plain).help(candidate.title(appName: appName))
                    .accessibilityLabel(candidate.title(appName: appName))
                    .accessibilityAddTraits(candidate == step ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")

            HStack(spacing: 12) {
                if step != .finish {
                    Button(isRevisiting ? "Close" : "Skip Setup", action: appModel.completeOnboarding)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let previous = step.previous {
                    Button("Back") { show(previous) }
                }
                Button(continueTitle) {
                    if let next = step.next { show(next) } else { appModel.completeOnboarding() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var continueTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .finish: isRevisiting ? "Done" : "Start Using \(appName)"
        default: "Continue"
        }
    }
}

enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome, windows, menuBar, statistics, keyboard, capture, input, cleaning, permissions, finish

    var id: Int { rawValue }

    static var initial: OnboardingStep {
        #if DEBUG
        // Development aid: open at a given step when taking screenshots.
        if let raw = ProcessInfo.processInfo.environment["MACMENDER_ONBOARDING_STEP"].flatMap(Int.init),
           let step = OnboardingStep(rawValue: raw) {
            return step
        }
        #endif
        return .welcome
    }

    /// The permission page needs its room for instructions.
    var hasStage: Bool { self != .permissions }

    func title(appName: String) -> String {
        switch self {
        case .welcome: "Welcome to \(appName)"
        case .windows: "Find Any Window"
        case .menuBar: "A Menu Bar That Fits"
        case .keyboard: "Keep Your Hands on the Keys"
        case .capture: "Take a Snip. Make It Yours."
        case .statistics: "Your Mac at a Glance"
        case .cleaning: "See What’s Taking Up Space"
        case .input: "Scroll and Click Your Way"
        case .permissions: "Choose What to Allow"
        case .finish: "You’re All Set"
        }
    }

    func subtitle(appName: String) -> String {
        switch self {
        case .welcome: "Take a quick tour and choose how your Mac works for you."
        case .windows: "See them from the Dock, or flick through them with ⌥ Tab."
        case .menuBar: "Less space between icons, and one panel for everything behind them."
        case .keyboard: "Open apps, place windows, and paste what you copied earlier."
        case .capture: "Choose an area, window or display. Add a note, draw an arrow or cover private details before you share."
        case .statistics: "Click a reading to see its history. Click the M for Quick Controls."
        case .cleaning: "Scan with Mole, check the results in Finder and review your selection before anything moves to the Trash."
        case .input: "Tune the trackpad and the mouse separately."
        case .permissions: "\(appName) can’t see windows or respond to shortcuts without it."
        case .finish: "\(appName) is running, and lives in the menu bar."
        }
    }

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}
