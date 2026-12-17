import AppKit
import Carbon
import Combine
import SwiftUI

@MainActor
final class LauncherService: ObservableObject {
    @Published var query: String = "" {
        didSet {
            updateResults(resetSelection: true)
        }
    }
    @Published var isEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledDefaultsKey)
            syncHotkeys()
        }
    }
    @Published var launcherShortcut: CustomHotkey {
        didSet {
            Self.saveHotkey(launcherShortcut, forKey: Self.launcherShortcutKey)
            syncHotkeys()
        }
    }
    @Published var snapLeftShortcut: CustomHotkey {
        didSet {
            Self.saveHotkey(snapLeftShortcut, forKey: Self.snapLeftShortcutKey)
            syncHotkeys()
        }
    }
    @Published var snapRightShortcut: CustomHotkey {
        didSet {
            Self.saveHotkey(snapRightShortcut, forKey: Self.snapRightShortcutKey)
            syncHotkeys()
        }
    }
    @Published var snapMaximizeShortcut: CustomHotkey {
        didSet {
            Self.saveHotkey(snapMaximizeShortcut, forKey: Self.snapMaximizeShortcutKey)
            syncHotkeys()
        }
    }
    @Published var snapRestoreShortcut: CustomHotkey {
        didSet {
            Self.saveHotkey(snapRestoreShortcut, forKey: Self.snapRestoreShortcutKey)
            syncHotkeys()
        }
    }
    @Published var directSnapHotkeysEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(directSnapHotkeysEnabled, forKey: Self.directSnapDefaultsKey)
            syncHotkeys()
        }
    }
    @Published var snapAssistEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(snapAssistEnabled, forKey: Self.snapAssistDefaultsKey)
            if !snapAssistEnabled {
                snapAssist.dismiss()
            }
        }
    }
    @Published private(set) var results: [LauncherItem] = []
    @Published private(set) var selectedIndex: Int = 0
    @Published private(set) var keyboardNavigationID: Int = 0
    @Published private(set) var isShowing: Bool = false
    @Published private(set) var statusMessage: String?
    @Published private(set) var needsAccessibilityPermission: Bool = false
    @Published private(set) var focusRequestID: Int = 0
    @Published private(set) var isHotkeyRegistered: Bool = false
    @Published private(set) var areSnapHotkeysRegistered: Bool = false

    var onOpenClipboard: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onPasteClipboardContent: ((UUID) -> Void)?
    var clipboardContextProvider: (() -> (shortcut: String, entries: [ClipboardEntry]))?

    let appCatalog: AppCatalogService
    let snapAssist: SnapAssistService
    private let hotkey: GlobalHotkeyService
    private let snapper: WindowSnapperService
    private let permissions: PermissionService

    private var isRuntimeActive: Bool = false
    private var panel: LauncherPanel?
    private var localKeyMonitor: Any?
    private var resignKeyObserver: Any?
    private var targetApplication: NSRunningApplication?
    private var usageCounts: [String: Int]
    private var cancellables = Set<AnyCancellable>()

    private static let launcherHotkeyID: UInt32 = 1
    private static let snapLeftHotkeyID: UInt32 = 10
    private static let snapRightHotkeyID: UInt32 = 11
    private static let snapUpHotkeyID: UInt32 = 12
    private static let snapDownHotkeyID: UInt32 = 13

    private static let panelWidth: CGFloat = 652
    private static let panelHeight: CGFloat = 484
    private static let enabledDefaultsKey = "macMender.launcher.enabled"
    private static let launcherShortcutKey = "macMender.launcher.customShortcut"
    private static let snapLeftShortcutKey = "macMender.snap.leftShortcut"
    private static let snapRightShortcutKey = "macMender.snap.rightShortcut"
    private static let snapMaximizeShortcutKey = "macMender.snap.maximizeShortcut"
    private static let snapRestoreShortcutKey = "macMender.snap.restoreShortcut"
    private static let directSnapDefaultsKey = "macMender.launcher.directSnapHotkeysEnabled"
    private static let snapAssistDefaultsKey = "macMender.launcher.snapAssistEnabled"
    private static let usageDefaultsKey = "macMender.launcher.usageCounts"

    init(
        permissions: PermissionService,
        hotkey: GlobalHotkeyService,
        appCatalog: AppCatalogService = AppCatalogService(),
        snapper: WindowSnapperService = WindowSnapperService(),
        windowCatalog: any WindowCatalogProviding = WindowCatalogService()
    ) {
        self.permissions = permissions
        self.hotkey = hotkey
        self.appCatalog = appCatalog
        self.snapper = snapper
        self.snapAssist = SnapAssistService(catalog: windowCatalog, snapper: snapper)

        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.enabledDefaultsKey) != nil {
            self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
        }
        if defaults.object(forKey: Self.directSnapDefaultsKey) != nil {
            self.directSnapHotkeysEnabled = defaults.bool(forKey: Self.directSnapDefaultsKey)
        }
        if defaults.object(forKey: Self.snapAssistDefaultsKey) != nil {
            self.snapAssistEnabled = defaults.bool(forKey: Self.snapAssistDefaultsKey)
        }
        self.launcherShortcut = Self.loadHotkey(forKey: Self.launcherShortcutKey) ?? .defaultLauncher
        self.snapLeftShortcut = Self.loadHotkey(forKey: Self.snapLeftShortcutKey) ?? .defaultSnapLeft
        self.snapRightShortcut = Self.loadHotkey(forKey: Self.snapRightShortcutKey) ?? .defaultSnapRight
        self.snapMaximizeShortcut = Self.loadHotkey(forKey: Self.snapMaximizeShortcutKey) ?? .defaultSnapMaximize
        self.snapRestoreShortcut = Self.loadHotkey(forKey: Self.snapRestoreShortcutKey) ?? .defaultSnapRestore
        self.usageCounts = defaults.dictionary(forKey: Self.usageDefaultsKey) as? [String: Int] ?? [:]

        appCatalog.$apps
            .sink { [weak self] _ in
                self?.updateResults(resetSelection: false)
            }
            .store(in: &cancellables)

        NSWorkspace.shared.publisher(for: \.isVoiceOverEnabled)
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.syncHotkeys() }
            }
            .store(in: &cancellables)

        updateResults(resetSelection: true)
    }

    var selectedItem: LauncherItem? {
        guard results.indices.contains(selectedIndex) else { return nil }
        return results[selectedIndex]
    }

    func start() {
        appCatalog.refreshIfNeeded()
        // Called on every settings change; shortcuts that are already in place stay put.
        let isUpToDate = isRuntimeActive
            && isHotkeyRegistered == isEnabled
            && areSnapHotkeysRegistered == snapHotkeysAllowed
        guard !isUpToDate else { return }
        isRuntimeActive = true
        syncHotkeys()
    }

    func stop() {
        isRuntimeActive = false
        dismiss()
        snapAssist.dismiss()
        unregisterAllLauncherHotkeys()
    }

    func rescanApps() {
        appCatalog.refresh()
    }

    func toggle() {
        if isShowing {
            dismiss()
        } else {
            show()
        }
    }

    func show() {
        if snapAssist.isShowing { snapAssist.dismiss() }
        if let frontmost = NSWorkspace.shared.frontmostApplication {
            targetApplication = frontmost
        }

        let panel = ensurePanel()
        positionPanel(panel)
        panel.presentSearch()
        focusRequestID &+= 1
        let request = focusRequestID
        isShowing = true
        installLocalKeyMonitor()

        // AppKit may finish key-window transfer on the next turn. Never reclaim
        // focus for a closed panel or replace text already entered by the user.
        let needsKeyRetry = !panel.isKeyWindow
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isShowing, self.focusRequestID == request else { return }
            if needsKeyRetry, !panel.isKeyWindow, panel.isVisible { panel.makeKey() }
            panel.focusSearch()
        }

        // Instant in-memory state refresh (zero disk I/O on open).
        appCatalog.updateRunningStatesInMemory()
        appCatalog.refreshIfNeeded()

        needsAccessibilityPermission = !snapper.isAccessibilityTrusted
        statusMessage = nil
        if !query.isEmpty {
            query = ""
        } else {
            updateResults(resetSelection: true)
        }
    }

    func dismiss() {
        removeLocalKeyMonitor()
        isShowing = false
        panel?.orderOut(nil)
    }

    func moveSelection(delta: Int) {
        guard !results.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + results.count) % results.count
        keyboardNavigationID &+= 1
    }

    func select(index: Int) {
        guard results.indices.contains(index) else { return }
        selectedIndex = index
    }

    func executeSelected() {
        guard let item = selectedItem else { return }
        execute(item)
    }

    func executeAt(index: Int) {
        guard results.indices.contains(index) else { return }
        selectedIndex = index
        execute(results[index])
    }

    func execute(_ item: LauncherItem) {
        switch item {
        case .calculation(_, let result):
            NSPasteboard.general.clearContents()
            // Thousands separators are for reading; pasted numbers should stay plain.
            NSPasteboard.general.setString(result.replacingOccurrences(of: ",", with: ""), forType: .string)
            dismiss()

        case .openURL(_, let url):
            dismiss()
            NSWorkspace.shared.open(url)

        case .quickAction(let action, _, _):
            recordUsage(for: item)
            dismiss()
            switch action {
            case .clipboardHistory:
                DispatchQueue.main.async { [weak self] in
                    self?.onOpenClipboard?()
                }
            case .macMenderSettings:
                DispatchQueue.main.async { [weak self] in
                    self?.onOpenSettings?()
                }
            case .lockScreen:
                // Turning the display off only locks a Mac that asks for its password right away,
                // so it is just the fallback.
                if !PrivateWindowAPI.lockScreen() {
                    Self.runPowerCommand("displaysleepnow")
                }
            case .sleepMac:
                Self.runPowerCommand("sleepnow")
            }

        case .clipboardSnippet(let id, _, let content, _):
            dismiss()
            if let onPasteClipboardContent {
                onPasteClipboardContent(id)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(content, forType: .string)
            }

        case .snap(let action):
            let result = snapper.snap(action, targetApplication: targetApplication)
            switch result {
            case .snapped(let context):
                recordUsage(for: item)
                needsAccessibilityPermission = false
                statusMessage = nil
                dismiss()
                if snapAssistEnabled, action == .leftHalf || action == .rightHalf {
                    snapAssist.present(after: context)
                }
            case .restored:
                dismiss()
            case .permissionRequired:
                needsAccessibilityPermission = true
                statusMessage = "Accessibility permission is required to snap windows."
                requestAccessibilityPermission()
            case .noActiveWindow:
                statusMessage = "No active window available to snap."
            case .failed(let reason):
                statusMessage = reason
            }

        case .app(let app):
            recordUsage(for: item)
            appCatalog.recordAppActivation(at: app.url)
            dismiss()
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: app.url, configuration: config)

        case .webSearch(let searchQuery):
            dismiss()
            if let url = LauncherSearchEngine.webSearchURL(for: searchQuery) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func triggerDirectSnap(_ action: WindowSnapAction) {
        dismiss()
        let result = snapper.snap(action)
        switch result {
        case .snapped(let context):
            if snapAssistEnabled, action == .leftHalf || action == .rightHalf {
                snapAssist.present(after: context)
            } else {
                snapAssist.dismiss()
            }
        case .permissionRequired:
            permissions.requestAccessibility()
        case .restored, .noActiveWindow, .failed:
            break
        }
    }

    func triggerDirectRestoreOrCenter() {
        dismiss()
        snapAssist.dismiss()
        if case .permissionRequired = snapper.restoreOrCenter() {
            permissions.requestAccessibility()
        }
    }

    func requestAccessibilityPermission() {
        permissions.requestAccessibility()
        needsAccessibilityPermission = !snapper.isAccessibilityTrusted
    }

    func openAccessibilitySettings() {
        permissions.openAccessibilitySettings()
    }

    private func syncHotkeys() {
        guard isRuntimeActive else {
            unregisterAllLauncherHotkeys()
            return
        }

        if isEnabled {
            isHotkeyRegistered = hotkey.register(
                id: Self.launcherHotkeyID,
                keyCode: launcherShortcut.keyCode,
                modifiers: launcherShortcut.carbonModifiers
            ) { [weak self] in
                self?.toggle()
            } && !launcherShortcut.isUsedByMacOS
            if isHotkeyRegistered, panel == nil {
                // Build the field while hidden so the first shortcut doesn't wait on SwiftUI.
                let panel = ensurePanel()
                positionPanel(panel)
                panel.contentView?.layoutSubtreeIfNeeded()
            }
        } else {
            hotkey.unregister(id: Self.launcherHotkeyID)
            isHotkeyRegistered = false
        }

        if snapHotkeysAllowed {
            let leftOK = hotkey.register(id: Self.snapLeftHotkeyID, keyCode: snapLeftShortcut.keyCode, modifiers: snapLeftShortcut.carbonModifiers) { [weak self] in
                self?.triggerDirectSnap(.leftHalf)
            }
            let rightOK = hotkey.register(id: Self.snapRightHotkeyID, keyCode: snapRightShortcut.keyCode, modifiers: snapRightShortcut.carbonModifiers) { [weak self] in
                self?.triggerDirectSnap(.rightHalf)
            }
            let upOK = hotkey.register(id: Self.snapUpHotkeyID, keyCode: snapMaximizeShortcut.keyCode, modifiers: snapMaximizeShortcut.carbonModifiers) { [weak self] in
                self?.triggerDirectSnap(.maximize)
            }
            let downOK = hotkey.register(id: Self.snapDownHotkeyID, keyCode: snapRestoreShortcut.keyCode, modifiers: snapRestoreShortcut.carbonModifiers) { [weak self] in
                self?.triggerDirectRestoreOrCenter()
            }
            areSnapHotkeysRegistered = leftOK && rightOK && upOK && downOK
        } else {
            unregisterSnapHotkeys()
        }
    }

    /// VoiceOver moves with ⌃⌥ and the arrow keys, so the snap shortcuts step aside while it is on.
    private var snapHotkeysAllowed: Bool {
        directSnapHotkeysEnabled && !NSWorkspace.shared.isVoiceOverEnabled
    }

    private func unregisterSnapHotkeys() {
        hotkey.unregister(id: Self.snapLeftHotkeyID)
        hotkey.unregister(id: Self.snapRightHotkeyID)
        hotkey.unregister(id: Self.snapUpHotkeyID)
        hotkey.unregister(id: Self.snapDownHotkeyID)
        areSnapHotkeysRegistered = false
    }

    private func unregisterAllLauncherHotkeys() {
        hotkey.unregister(id: Self.launcherHotkeyID)
        isHotkeyRegistered = false
        unregisterSnapHotkeys()
    }

    private static func saveHotkey(_ hotkey: CustomHotkey, forKey key: String) {
        if let data = try? JSONEncoder().encode(hotkey) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func loadHotkey(forKey key: String) -> CustomHotkey? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CustomHotkey.self, from: data)
    }

    private func recordUsage(for item: LauncherItem) {
        usageCounts[item.id, default: 0] += 1
        UserDefaults.standard.set(usageCounts, forKey: Self.usageDefaultsKey)
    }

    private func updateResults(resetSelection: Bool) {
        let clipContext = clipboardContextProvider?()
        results = LauncherSearchEngine.filter(
            query: query,
            apps: appCatalog.apps,
            usageCounts: usageCounts,
            recentAppPaths: appCatalog.recentAppPaths,
            clipboardShortcut: clipContext?.shortcut,
            clipboardEntries: clipContext?.entries ?? []
        )
        if resetSelection || results.isEmpty || selectedIndex >= results.count {
            selectedIndex = 0
        }
    }

    private func ensurePanel() -> LauncherPanel {
        if let panel {
            return panel
        }

        let panel = LauncherPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false

        let rootView = LauncherPanelView(service: self)
            .padding(32)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = panel.contentView?.bounds ?? NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView

        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isShowing else { return }
                let request = self.focusRequestID
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isShowing, self.focusRequestID == request,
                          self.panel?.isKeyWindow == false else { return }
                    self.dismiss()
                }
            }
        }

        self.panel = panel
        return panel
    }

    private func positionPanel(_ panel: NSPanel) {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }

        let size = panel.frame.size
        let x = (visible.midX - size.width / 2).rounded()
        let y = (visible.minY + visible.height * 0.62 - size.height / 2).rounded()
        let clampedY = max(visible.minY + 16, min(y, visible.maxY - size.height - 16))
        panel.setFrameOrigin(CGPoint(x: x, y: clampedY))
    }

    private func installLocalKeyMonitor() {
        removeLocalKeyMonitor()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isShowing, let panel = self.panel, panel.isKeyWindow,
                  event.window == nil || event.window === panel else { return event }
            panel.focusSearch()

            // Cmd+1 through Cmd+9 instant launch (Alfred / Raycast style).
            let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if mods == .command, let chars = event.charactersIgnoringModifiers, let digit = Int(chars), (1...9).contains(digit) {
                let targetIndex = digit - 1
                if self.results.indices.contains(targetIndex) {
                    self.executeAt(index: targetIndex)
                    return nil
                }
            }

            switch event.keyCode {
            case 126: // Up arrow
                self.moveSelection(delta: -1)
                return nil
            case 125: // Down arrow
                self.moveSelection(delta: 1)
                return nil
            case 36, 76: // Return / Enter
                self.executeSelected()
                return nil
            case 53: // Escape
                self.dismiss()
                return nil
            default:
                return event
            }
        }
    }

    private func removeLocalKeyMonitor() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private static func runPowerCommand(_ command: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = [command]
        try? task.run()
    }
}

/// Borderless non-activating panel that can still become key so the search field
/// receives keyboard input without stealing focus from the frontmost application.
final class LauncherPanel: NSPanel {
    func presentSearch() {
        if let field = initialFirstResponder as? PanelSearchField {
            field.stringValue = ""
            field.currentEditor()?.string = ""
        }
        // Ask for keyboard ownership before drawing the glass and results.
        makeKey()
        orderFrontRegardless()
        if !isKeyWindow { makeKey() }
        focusSearch()
    }

    override func becomeKey() {
        super.becomeKey()
        focusSearch()
    }

    func focusSearch() {
        guard isKeyWindow, let field = initialFirstResponder as? PanelSearchField,
              field.window === self, field.currentEditor() == nil else { return }
        makeFirstResponder(field)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
