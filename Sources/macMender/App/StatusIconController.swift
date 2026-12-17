import AppKit
import Combine

/// Owns the menu bar item that shows macMender's compact Wi-Fi, sound, and battery icons.
@MainActor
final class StatusIconController: NSObject {
    private let monitor = SystemStatusMonitor()
    private let controls = SystemControls()
    private let mixer = AppVolumeMixer()
    private var appModel: AppModel?
    private var openSettings: ((SettingsSection) -> Void)?
    private var statusItem: NSStatusItem?
    private var visibilityObservation: NSKeyValueObservation?
    private let panel = ControlPanelPresenter()
    private var content: StatusIconContent?
    private var scrollMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    func install(appModel: AppModel, openSettings: @escaping (SettingsSection) -> Void) {
        self.openSettings = openSettings
        guard self.appModel !== appModel else { return }
        self.appModel = appModel
        cancellables.removeAll()
        panel.onOpen = { [weak self] in self?.monitorEverything() }
        panel.onClose = { [weak self] in self?.monitorShownIcons() }

        let settings = appModel.store.$config.map(\.appBehavior.statusIcons).removeDuplicates()
        settings
            .sink { [weak self] settings in
                self?.monitor.monitor(Self.shownModules(settings))
                self?.mixer.setEnabled(settings.isEnabled)
            }
            .store(in: &cancellables)
        Publishers.CombineLatest4(settings, monitor.$wifi, monitor.$sound, monitor.$battery)
            .map { StatusIconContent(wifi: $1, sound: $2, battery: $3, settings: $0) }
            .removeDuplicates()
            // Published values arrive before they are stored; wait so one change draws once.
            .debounce(for: .milliseconds(20), scheduler: RunLoop.main)
            .sink { [weak self] in self?.show($0) }
            .store(in: &cancellables)
    }

    private static func shownModules(_ settings: StatusIconSettings) -> Set<StatusModule> {
        settings.isEnabled ? Set(settings.modules) : []
    }

    private func monitorEverything() {
        monitor.isShowingWiFiDetails = true
        monitor.monitor(Set(StatusModule.allCases))
        controls.refreshDisplay()
        mixer.setShown(true)
    }

    /// The panel needs every status, but once it closes only the icons do.
    private func monitorShownIcons() {
        guard let appModel else { return }
        mixer.setShown(false)
        monitor.isShowingWiFiDetails = false
        monitor.monitor(Self.shownModules(appModel.store.config.appBehavior.statusIcons))
    }

    private func show(_ content: StatusIconContent) {
        self.content = content
        guard content.settings.isEnabled, !content.modules.isEmpty else {
            removeItem()
            return
        }
        let item = statusItem ?? makeItem()
        guard let button = item.button else { return }
        let image = StatusIconRenderer.image(for: content)
        button.image = image
        // The same gap continues past the ends, with enough left over to click comfortably.
        item.length = image.size.width + CGFloat(max(4, content.settings.spacing))
        button.setAccessibilityValue(content.accessibilityValue)
        button.toolTip = content.modules.map { "\($0.title): \(content.summary(for: $0))" }.joined(separator: "\n")
    }

    private func makeItem() -> NSStatusItem {
        let name = AppIdentity.isDevBuild ? "macMenderDev.StatusIcons" : "macMender.StatusIcons"
        Self.seedPositionBesideControlCenter(autosaveName: name)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = name
        item.behavior = .removalAllowed
        item.isVisible = true
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel("Status icons")
        }
        // Dragging the item out of the menu bar is the same as turning it off.
        visibilityObservation = item.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            guard change.newValue == false else { return }
            Task { @MainActor in self?.turnOff() }
        }
        // macOS 27 draws the menu bar in another process and keeps scrolling to itself, so this
        // watches from outside and acts only when the pointer is over the speaker.
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.scrolled(event) }
        }
        statusItem = item
        return item
    }

    private func removeItem() {
        visibilityObservation = nil
        scrollMonitor.map(NSEvent.removeMonitor)
        scrollMonitor = nil
        panel.close()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
        statusItem = nil
    }

    private func turnOff() {
        appModel?.store.config.appBehavior.statusIcons.isEnabled = false
        appModel?.store.save()
    }

    /// Starts beside Control Center, where Apple's own icons sit. A new item would otherwise join
    /// the far end of the bar, which on a crowded Mac is inside the overflow.
    private static func seedPositionBesideControlCenter(autosaveName: String) {
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        guard UserDefaults.standard.object(forKey: key) == nil else { return }
        let controlCenter = CFPreferencesCopyAppValue(
            "NSStatusItem Preferred Position BentoBox-0" as CFString, AppleMenuBarIcons.domain
        ) as? Double
        UserDefaults.standard.set((controlCenter ?? 140) + 2, forKey: key)
    }

    // MARK: Clicks

    @objc private func clicked(_ button: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu(from: button)
        } else {
            togglePanel()
        }
    }

    private func scrolled(_ event: NSEvent) {
        // Ignoring the glide after a trackpad swipe keeps the volume where the fingers left it.
        guard event.momentumPhase.isEmpty, let button = statusItem?.button, moduleUnderPointer(in: button) == .sound,
              let volume = monitor.sound.volume else { return }
        // Only trackpads report a phase; a mouse may also be reversed by macMender itself.
        let isReversedMouse = event.phase.isEmpty && appModel?.activeProfile.isExternalMouseReverseScrollingEnabled == true
        monitor.setVolume(volume + Self.volumeChange(
            scrollDelta: event.scrollingDeltaY,
            isPrecise: event.hasPreciseScrollingDeltas,
            isReversed: event.isDirectionInvertedFromDevice != isReversedMouse
        ))
    }

    /// Scrolling up turns the volume up, whichever way the Mac scrolls. One notch of a mouse wheel
    /// is one press of a volume key.
    nonisolated static func volumeChange(scrollDelta: Double, isPrecise: Bool, isReversed: Bool) -> Double {
        guard scrollDelta != 0 else { return 0 }
        let upward = isReversed ? -scrollDelta : scrollDelta
        return isPrecise ? upward * 0.0015 : (upward > 0 ? 1 : -1) / 16
    }

    /// macOS 27 reports every click in the middle of the item, so this asks where the pointer is.
    /// It is `nil` when the pointer is elsewhere, as when VoiceOver presses the item.
    private func moduleUnderPointer(in button: NSStatusBarButton) -> StatusModule? {
        guard let content, let window = button.window, window.frame.contains(NSEvent.mouseLocation) else { return nil }
        let layout = StatusIconRenderer.layout(for: content)
        let x = button.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil).x
        return layout.module(at: x - (button.bounds.width - layout.width) / 2)
    }

    private func togglePanel(isEditing: Bool = false) {
        guard let appModel, let window = statusItem?.button?.window else { return }
        panel.toggle(
            ControlPanelView(appModel: appModel, monitor: monitor, controls: controls, mixer: mixer, isEditing: isEditing) { [weak self] in
                self?.open($0)
            },
            below: window.frame,
            on: window.screen
        )
    }

    private func open(_ destination: ControlPanelDestination) {
        panel.close()
        switch destination {
        case .url(let url): NSWorkspace.shared.open(url)
        case .screenshot:
            if let capture = appModel?.capture, capture.enabled {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { capture.capture() }
            } else {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"))
            }
        case .lockScreen: PrivateWindowAPI.lockScreen()
        case .launcher: appModel?.launcher.show()
        case .clipboard: appModel?.clipboard.show()
        case .settings(let section): openSettings?(section)
        }
    }

    private func showMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Edit Controls…", action: #selector(editControls), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Menu Bar Settings…", action: #selector(openMenuBarSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Remove from Menu Bar", action: #selector(removeFromMenuBar), keyEquivalent: "").target = self
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
    }

    @objc private func editControls() { togglePanel(isEditing: true) }
    @objc private func openMenuBarSettings() { openSettings?(.menuBarSpacing) }
    @objc private func removeFromMenuBar() { turnOff() }
}
