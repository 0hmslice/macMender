import AppKit
import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var selectedSection: SettingsSection = .overview
    /// Shows the welcome tour again, without resetting anything.
    @Published var isShowingTour = false
    @Published private(set) var isRefreshingStatus = false
    @Published private(set) var lastStatusRefresh: Date?
    #if DEBUG
    /// Development aid: lets the screenshot helper open the menu bar popover.
    var debugShowPopover: (() -> Void)?
    #endif
    @Published private(set) var lastStatusRefreshSummary = "Not refreshed yet"
    @Published private(set) var firstWindowReadyAt: Date?
    @Published private(set) var runtimeStartedAt: Date?
    @Published private(set) var navigationPresentationID = 0

    let store: ProfileStore
    let permissions: PermissionService
    let dock: DockPreferencesService
    let loginItems: LoginItemService
    let menuBarSpacing: MenuBarSpacingService
    let appIconSpacing = AppIconSpacingService()
    let diagnostics: DiagnosticsService
    let systemEvents: SystemEventService
    let windowSwitcher: WindowSwitcherService
    let dockHover: DockHoverService
    let dockPreview: DockPreviewController
    let multitouchMiddleClick: MultitouchMiddleClickService
    let globalHotkeys: GlobalHotkeyService
    let launcher: LauncherService
    let stats = MacStats()
    let cleaner = MoleCleaner()
    let capture: QuickCapture
    let clipboard: ClipboardHistoryService
    let keepAwake = KeepAwakeService()

    private var cancellables = Set<AnyCancellable>()
    private var lastFullRefresh: Date?
    private var hasStartedRuntime = false
    private let modelCreatedAt = Date()

    init(
        store: ProfileStore = ProfileStore(),
        permissions: PermissionService = PermissionService(),
        dock: DockPreferencesService = DockPreferencesService(),
        loginItems: LoginItemService = LoginItemService(),
        menuBarSpacing: MenuBarSpacingService = MenuBarSpacingService(),
        diagnostics: DiagnosticsService = DiagnosticsService(),
        systemEvents: SystemEventService = SystemEventService(),
        windowSwitcher: WindowSwitcherService = WindowSwitcherService(),
        dockHover: DockHoverService = DockHoverService(),
        dockPreview: DockPreviewController = DockPreviewController(),
        multitouchMiddleClick: MultitouchMiddleClickService = MultitouchMiddleClickService(),
        globalHotkeys: GlobalHotkeyService = GlobalHotkeyService(),
        launcher: LauncherService? = nil,
        clipboard: ClipboardHistoryService? = nil
    ) {
        self.store = store
        self.permissions = permissions
        self.dock = dock
        self.loginItems = loginItems
        self.menuBarSpacing = menuBarSpacing
        self.diagnostics = diagnostics
        self.systemEvents = systemEvents
        self.windowSwitcher = windowSwitcher
        self.dockHover = dockHover
        self.dockPreview = dockPreview
        WindowDiscoveryEngine.configureAccessibilityTimeout()
        self.multitouchMiddleClick = multitouchMiddleClick
        self.globalHotkeys = globalHotkeys
        self.launcher = launcher ?? LauncherService(permissions: permissions, hotkey: globalHotkeys)
        self.capture = QuickCapture(hotkey: globalHotkeys)
        self.clipboard = clipboard ?? ClipboardHistoryService(
            hotkey: globalHotkeys,
            historyURL: store.applicationSupportDirectory.appendingPathComponent("clipboard-history.json")
        )
        bindChildChanges()
        bindGlassTint()
        wireRuntimeHandlers()
        observeLifecycle()
    }

    var activeProfile: MacMenderProfile {
        store.activeProfile
    }

    var shouldShowProfileSwitcher: Bool {
        store.config.shouldShowProfileSwitcher
    }

    var profileSwitcherIdentity: String {
        store.config.profileSwitcherIdentity
    }

    var runningStatusTitle: String {
        if !store.config.hasCompletedOnboarding { return "Setup Required" }
        if store.config.safeModeEnabled { return "Paused" }
        if permissions.accessibility != .granted { return "Needs Accessibility" }
        if !systemEvents.status.eventTapRunning { return "Starting" }
        return "Running"
    }

    var runningStatusDetail: String {
        if !store.config.hasCompletedOnboarding {
            return "Open Settings to finish onboarding"
        }
        if store.config.safeModeEnabled {
            return "macMender is paused"
        }
        if permissions.accessibility != .granted {
            return "Open Settings to finish setup"
        }
        return systemEvents.status.lastEventDescription
    }

    var runningStatusSymbol: String {
        if !store.config.hasCompletedOnboarding { return "arrow.right.circle.fill" }
        if store.config.safeModeEnabled { return "pause.circle.fill" }
        if permissions.accessibility != .granted { return "exclamationmark.triangle.fill" }
        return "checkmark.circle.fill"
    }

    func refreshSystemState(force: Bool = false) {
        if !force,
           let lastFullRefresh,
           Date().timeIntervalSince(lastFullRefresh) < 1.5 {
            updateRuntime()
            return
        }
        lastFullRefresh = Date()
        permissions.refresh()
        dock.refresh()
        loginItems.refresh()
        updateRuntime()
    }

    func refreshStatus() {
        guard !isRefreshingStatus else { return }
        isRefreshingStatus = true
        lastStatusRefreshSummary = "Updating status..."

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.permissions.refresh()
            self.dock.refresh()
            self.loginItems.refresh()
            self.updateRuntime()
            self.lastStatusRefresh = Date()
            self.lastStatusRefreshSummary = self.statusRefreshSummary()
            try? await Task.sleep(for: .milliseconds(300))
            self.isRefreshingStatus = false
        }
    }

    func startRuntimeIfNeeded() {
        guard !hasStartedRuntime else {
            refreshPassiveState()
            return
        }
        hasStartedRuntime = true
        runtimeStartedAt = Date()
        refreshSystemState(force: true)
        #if DEBUG
        dockPreview.runDebugSnapshotIfRequested(
            openSettings: { [weak self] section in self?.requestMainWindow(section: section) },
            showPopover: { [weak self] in self?.debugShowPopover?() },
            showSwitcher: { [weak self] in
                guard let self else { return }
                self.windowSwitcher.show(settings: self.activeProfile.windowSwitcher)
            },
            showLauncher: { [weak self] query in
                self?.launcher.show()
                self?.launcher.query = query
            },
            showClipboard: { [weak self] in self?.clipboard.show() }
        )
        #endif
    }

    func refreshPassiveState() {
        permissions.refresh()
        dock.refresh()
        loginItems.refresh()
    }

    func markFirstWindowReady() {
        if firstWindowReadyAt == nil {
            firstWindowReadyAt = Date()
        }
    }

    func toggleSafeMode() {
        store.config.safeModeEnabled.toggle()
        store.save()
        updateRuntime()
    }

    func setGlassTint(_ amount: Double?) {
        store.config.appBehavior.glassTint = amount.map(LiquidGlassTint.clamped)
        store.save()
    }

    func setStatusIcons(_ settings: StatusIconSettings) {
        guard settings != store.config.appBehavior.statusIcons else { return }
        store.config.appBehavior.statusIcons = settings
        store.save()
    }

    func setHideDockIcon(_ isHidden: Bool) {
        store.config.appBehavior.hideDockIcon = isHidden
        store.save()
        applyActivationPolicy()
        if isHidden {
            keepPreferencesWindowFrontIfVisible()
        }
    }

    func applyMenuBarSpacing(_ preference: MenuBarSpacingPreference) {
        let customValue = store.config.appBehavior.menuBarSpacingCustomValue
        menuBarSpacing.apply(preference, customValue: customValue) { [weak self] in
            guard let self else { return }
            store.config.appBehavior.menuBarSpacing = preference
            store.save()
        }
    }

    func applyMenuBarSpacing(_ preference: MenuBarSpacingPreference, customValue: Int) {
        let clampedValue = MenuBarSpacingPreference.clampedValue(customValue)
        menuBarSpacing.apply(preference, customValue: clampedValue) { [weak self] in
            guard let self else { return }
            store.config.appBehavior.menuBarSpacing = preference
            store.config.appBehavior.menuBarSpacingCustomValue = clampedValue
            store.save()
        }
    }

    func refreshMenuBarSpacingStatus() {
        menuBarSpacing.refreshCurrentValues()
    }

    func setActiveProfile(_ profileID: UUID) {
        store.setActiveProfile(profileID)
        updateRuntime()
    }

    func requestMainWindow(section: SettingsSection) {
        selectedSection = section
        navigationPresentationID &+= 1
    }

    func completeOnboarding() {
        isShowingTour = false
        guard !store.config.hasCompletedOnboarding else { return }
        store.completeOnboarding()
        selectedSection = .overview
        updateRuntime()
    }

    func resetToOnboarding() {
        store.resetToOnboarding()
        hasStartedRuntime = false
        selectedSection = .overview
        refreshSystemState(force: true)
    }

    func createProfile(named name: String) {
        store.createProfile(named: name)
        updateRuntime()
    }

    func deleteProfile(_ profileID: UUID) {
        store.deleteProfile(profileID)
        updateRuntime()
    }

    func updateActiveProfile(_ profile: MacMenderProfile) {
        let previousProfile = activeProfile
        store.updateActiveProfile(profile)
        let updatedProfile = activeProfile
        guard previousProfile != updatedProfile else { return }
        updateRuntimeAfterProfileChange(from: previousProfile, to: updatedProfile)
    }

    func setThreeFingerTapEnabled(_ isEnabled: Bool) {
        var profile = activeProfile
        profile.setThreeFingerTapEnabled(isEnabled)
        updateActiveProfile(profile)
    }

    var isExternalMouseReverseScrollingEnabled: Bool {
        activeProfile.isExternalMouseReverseScrollingEnabled
    }

    func setExternalMouseReverseScrollingEnabled(_ isEnabled: Bool) {
        var profile = activeProfile
        profile.setExternalMouseReverseScrollingEnabled(isEnabled)
        updateActiveProfile(profile)
    }

    func setDockPreviewsEnabled(_ isEnabled: Bool) {
        var profile = activeProfile
        profile.dockPreviews.enabled = isEnabled
        updateActiveProfile(profile)
    }

    func setWindowSwitcherEnabled(_ isEnabled: Bool) {
        var profile = activeProfile
        profile.windowSwitcher.enabled = isEnabled
        updateActiveProfile(profile)
    }

    func activateApp() {
        if !store.config.appBehavior.hideDockIcon {
            setActivationPolicyIfNeeded(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    @discardableResult
    func focusPreferencesWindow() -> Bool {
        activateApp()
        if let window = NSApp.windows.first(where: { $0.title == AppIdentity.displayName || $0.title == "macMender" || $0.identifier?.rawValue.contains("preferences") == true }) {
            window.level = .normal
            window.isReleasedWhenClosed = false
            window.makeKeyAndOrderFront(nil)
            return true
        }
        return false
    }

    @discardableResult
    func saveConfigurationNow() -> Result<URL, Error> {
        do {
            try store.saveToDisk()
            return .success(store.configURL)
        } catch {
            return .failure(error)
        }
    }

    func exportConfiguration(completion: ((Result<URL, Error>) -> Void)? = nil) {
        let panel = NSSavePanel()
        panel.title = "Export macMender Configuration"
        panel.nameFieldStringValue = "macMender-config.json"
        panel.allowedContentTypes = [.json]

        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                guard let self else { return }
                do {
                    try self.store.export(to: url)
                    completion?(.success(url))
                } catch {
                    NSSound.beep()
                    completion?(.failure(error))
                }
            }
        }
    }

    func chooseConfigurationImport(completion: @escaping (Result<ConfigurationImportPreview, Error>) -> Void) {
        let panel = NSOpenPanel()
        panel.title = "Import macMender Configuration"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                guard let self else { return }
                do {
                    let preview = try self.store.previewImport(from: url)
                    completion(.success(preview))
                } catch {
                    NSSound.beep()
                    completion(.failure(error))
                }
            }
        }
    }

    func importConfiguration(_ preview: ConfigurationImportPreview) -> Result<URL?, Error> {
        do {
            let backupURL = try store.importConfig(preview)
            refreshPassiveState()
            updateRuntime()
            return .success(backupURL)
        } catch {
            NSSound.beep()
            return .failure(error)
        }
    }

    func openConfigurationFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.configURL])
    }

    func updateRuntime() {
        applyActivationPolicy()
        let runtimePaused = store.config.safeModeEnabled || !store.config.hasCompletedOnboarding

        stats.setPaused(runtimePaused)
        if runtimePaused {
            keepAwake.stop()
            windowSwitcher.cancel()
            dockPreview.stop()
            launcher.stop()
            clipboard.stop()
            capture.stop()
        } else {
            launcher.start()
            clipboard.start()
            capture.start()
        }

        systemEvents.update(
            profile: activeProfile,
            safeModeEnabled: runtimePaused,
            accessibilityGranted: permissions.accessibility == .granted,
            featureToggles: store.config.featureToggles
        )

        applyDockPreviewRuntime(runtimePaused: runtimePaused)

        applyMiddleClickRuntime(runtimePaused: runtimePaused)
    }

    private func updateRuntimeAfterProfileChange(from previousProfile: MacMenderProfile, to currentProfile: MacMenderProfile) {
        let runtimePaused = store.config.safeModeEnabled || !store.config.hasCompletedOnboarding

        if previousProfile.scroll != currentProfile.scroll ||
            previousProfile.windowSwitcher != currentProfile.windowSwitcher ||
            previousProfile.middleClick != currentProfile.middleClick {
            systemEvents.update(
                profile: currentProfile,
                safeModeEnabled: runtimePaused,
                accessibilityGranted: permissions.accessibility == .granted,
                featureToggles: store.config.featureToggles
            )
        }

        if previousProfile.dockPreviews != currentProfile.dockPreviews {
            applyDockPreviewRuntime(runtimePaused: runtimePaused)
        }

        if previousProfile.middleClick != currentProfile.middleClick {
            applyMiddleClickRuntime(runtimePaused: runtimePaused)
        }
    }

    private func applyDockPreviewRuntime(runtimePaused: Bool) {
        dockPreview.update(settings: activeProfile.dockPreviews)

        if permissions.accessibility == .granted,
           !runtimePaused,
           store.config.featureToggles.windowSwitcher,
           activeProfile.dockPreviews.enabled {
            dockHover.start()
        } else {
            dockHover.stop()
            dockPreview.stop()
        }
    }

    private func applyMiddleClickRuntime(runtimePaused: Bool) {
        if permissions.accessibility == .granted,
           !runtimePaused,
           activeProfile.middleClick.enabled,
           activeProfile.middleClick.trigger == .experimentalThreeFinger {
            multitouchMiddleClick.start()
        } else {
            multitouchMiddleClick.stop()
        }
    }

    private func applyActivationPolicy() {
        let shouldHideDockIcon = store.config.hasCompletedOnboarding && store.config.appBehavior.hideDockIcon
        setActivationPolicyIfNeeded(shouldHideDockIcon ? .accessory : .regular)
    }

    private func setActivationPolicyIfNeeded(_ policy: NSApplication.ActivationPolicy) {
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
    }

    private func keepPreferencesWindowFrontIfVisible() {
        guard let window = NSApp.windows.first(where: { $0.title == AppIdentity.displayName || $0.title == "macMender" || $0.identifier?.rawValue.contains("preferences") == true }),
              window.isVisible else {
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        window.level = .normal
        window.makeKeyAndOrderFront(nil)
    }

    /// Follows the setting wherever it changes: the slider, an import, or a reset.
    private func bindGlassTint() {
        store.$config
            .map(\.appBehavior.glassTint)
            .removeDuplicates()
            .sink { LiquidGlassTint.apply($0) }
            .store(in: &cancellables)
    }

    private func bindChildChanges() {
        [
            store.objectWillChange.eraseToAnyPublisher(),
            permissions.objectWillChange.eraseToAnyPublisher(),
            dock.objectWillChange.eraseToAnyPublisher(),
            loginItems.objectWillChange.eraseToAnyPublisher(),
            menuBarSpacing.objectWillChange.eraseToAnyPublisher(),
            diagnostics.objectWillChange.eraseToAnyPublisher(),
            systemEvents.objectWillChange.eraseToAnyPublisher(),
            windowSwitcher.objectWillChange.eraseToAnyPublisher(),
            dockHover.objectWillChange.eraseToAnyPublisher(),
            multitouchMiddleClick.objectWillChange.eraseToAnyPublisher(),
            launcher.objectWillChange.eraseToAnyPublisher(),
            capture.objectWillChange.eraseToAnyPublisher(),
            clipboard.objectWillChange.eraseToAnyPublisher(),
            keepAwake.objectWillChange.eraseToAnyPublisher()
        ]
        .forEach { publisher in
            publisher
                .sink { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.objectWillChange.send()
                    }
                }
                .store(in: &cancellables)
        }
    }

    private func wireRuntimeHandlers() {
        systemEvents.onShowSwitcher = { [weak self] backwards in
            guard let self else { return }
            self.windowSwitcher.show(settings: self.activeProfile.windowSwitcher, backwards: backwards)
        }
        systemEvents.onCycleSwitcher = { [weak self] backwards in
            self?.windowSwitcher.cycle(backwards: backwards)
        }
        systemEvents.onCommitSwitcher = { [weak self] in
            self?.windowSwitcher.commit()
        }
        systemEvents.onCancelSwitcher = { [weak self] in
            self?.windowSwitcher.cancel()
        }
        systemEvents.onSwitcherCommand = { [weak self] command in
            guard let switcher = self?.windowSwitcher else { return }
            switch command {
            case .move(let columns, let rows): switcher.moveSelection(columns: columns, rows: rows)
            case .closeSelected: switcher.closeSelected()
            case .minimizeSelected: switcher.minimizeSelected()
            case .showOrCycle, .commit, .cancel, .ignore: break
            }
        }
        dockHover.onHoverChanged = { [weak self] target in
            self?.dockPreview.hoverChanged(target)
        }
        dockHover.onDockMouseDown = { [weak self] in
            self?.dockPreview.dockMouseDown()
        }
        dockPreview.dockItemLocator = { [weak self] bundleIdentifier in
            self?.dockHover.target(forBundleIdentifier: bundleIdentifier)
        }
        launcher.onOpenClipboard = { [weak self] in
            self?.clipboard.show()
        }
        launcher.onOpenSettings = { [weak self] in
            self?.requestMainWindow(section: .launcher)
            _ = self?.focusPreferencesWindow()
        }
        launcher.onPasteClipboardContent = { [weak self] id in
            guard let self, let item = self.clipboard.entries.first(where: { $0.id == id }) else { return }
            self.clipboard.paste(item)
        }
        launcher.clipboardContextProvider = { [weak self] in
            guard let self else { return ("", []) }
            return (self.clipboard.shortcut.displaySymbol, self.clipboard.isEnabled ? self.clipboard.entries : [])
        }
    }

    private func observeLifecycle() {
        NotificationCenter.default.publisher(for: NSApplication.didFinishLaunchingNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, !self.store.config.safeModeEnabled, self.store.config.hasCompletedOnboarding else { return }
                    self.launcher.start()
                    self.clipboard.start()
                    self.capture.start()
                    self.stats.setPaused(false)
                }
            }.store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.store.save()
                    self?.keepAwake.stop()
                    self?.systemEvents.stop()
                    self?.launcher.stop()
                    self?.clipboard.stop()
                    self?.capture.stop()
                    self?.stats.setPaused(true)
                }
            }.store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.keepAwake.stop()
                    self?.systemEvents.stop()
                    self?.windowSwitcher.cancel()
                    self?.dockHover.stop()
                    self?.dockPreview.stop()
                    self?.multitouchMiddleClick.stop()
                    self?.launcher.stop()
                    self?.clipboard.stop()
                    self?.capture.stop()
                    self?.stats.setPaused(true)
                }
            }.store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.refreshSystemState(force: true) }
            }.store(in: &cancellables)
    }

    private func statusRefreshSummary() -> String {
        if permissions.needsAttention {
            return "Updated permissions and service status. A permission still needs review."
        }
        if store.config.safeModeEnabled {
            return "Updated permissions and service status. macMender is paused."
        }
        return "Updated permissions, login item status, Dock defaults, and active helpers."
    }
}
