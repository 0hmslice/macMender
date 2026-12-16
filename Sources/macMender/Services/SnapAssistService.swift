import AppKit
import SwiftUI

/// Windows 11-style Snap Assist: after snapping a window to the left or right half,
/// presents open windows inside the opposite half of that display to complete a side-by-side split.
@MainActor
final class SnapAssistService: ObservableObject {
    @Published private(set) var isShowing = false
    @Published private(set) var candidates: [WindowSummary] = []
    @Published private(set) var selectedIndex = 0
    @Published private(set) var targetAction: WindowSnapAction = .rightHalf
    @Published private(set) var thumbnails: [WindowSummary.ID: NSImage] = [:]

    private let catalog: any WindowCatalogProviding
    private let snapper: WindowSnapperService

    private var panel: SnapAssistPanel?
    private var localKeyMonitor: Any?
    private var resignKeyObserver: Any?
    private var thumbnailTask: Task<Void, Never>?
    /// Room around the glass panel for its shadow.
    private static let shadowMargin: CGFloat = 32
    private var activeVisibleFrame: CGRect = .zero

    init(
        catalog: any WindowCatalogProviding = WindowCatalogService(),
        snapper: WindowSnapperService
    ) {
        self.catalog = catalog
        self.snapper = snapper
    }

    var selectedWindow: WindowSummary? {
        guard candidates.indices.contains(selectedIndex) else { return nil }
        return candidates[selectedIndex]
    }

    /// Presents Snap Assist in the opposite half of `context.screenVisibleFrame` if other windows exist.
    func present(after context: SnappedWindowContext) {
        let opposite: WindowSnapAction
        switch context.action {
        case .leftHalf:
            opposite = .rightHalf
        case .rightHalf:
            opposite = .leftHalf
        default:
            dismiss()
            return
        }

        let discovered = catalog.visibleWindows().filter { window in
            guard !window.isMinimized, !window.isAppHidden else {
                return false
            }
            if let snappedWindowID = context.windowID, let candidateID = window.windowID {
                return candidateID != snappedWindowID
            }
            return window.processIdentifier != context.processIdentifier
        }

        guard !discovered.isEmpty else {
            dismiss()
            return
        }

        targetAction = opposite
        activeVisibleFrame = context.screenVisibleFrame
        candidates = Array(discovered.prefix(8))
        selectedIndex = 0
        thumbnails = [:]

        let oppositeFrame = opposite.targetAppKitFrame(in: context.screenVisibleFrame)
        let panel = ensurePanel(fittingIn: oppositeFrame)
        isShowing = true
        panel.orderFrontRegardless()
        panel.makeKey()
        installLocalKeyMonitor()
        fetchThumbnails()
    }

    func dismiss() {
        removeLocalKeyMonitor()
        thumbnailTask?.cancel()
        thumbnailTask = nil
        isShowing = false
        panel?.orderOut(nil)
        // Release thumbnails immediately when closed so idle memory stays near zero.
        thumbnails = [:]
        candidates = []
    }

    func select(index: Int) {
        guard candidates.indices.contains(index) else { return }
        selectedIndex = index
    }

    func moveSelection(delta: Int) {
        guard !candidates.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + candidates.count) % candidates.count
    }

    func commitSelected() {
        guard let window = selectedWindow else {
            dismiss()
            return
        }
        commit(window)
    }

    func commit(_ window: WindowSummary) {
        let action = targetAction
        let frame = activeVisibleFrame
        dismiss()
        _ = catalog.activate(window, source: .keyboard, context: .none)
        _ = snapper.snapWindow(window, to: action, in: frame)
    }

    private func fetchThumbnails() {
        thumbnailTask?.cancel()
        let items = candidates
        thumbnailTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let images = await self.catalog.thumbnails(for: items, maxSize: CGSize(width: 220, height: 144))
            guard !Task.isCancelled, self.isShowing else { return }
            self.thumbnails = images
        }
    }

    private func ensurePanel(fittingIn oppositeHalfFrame: CGRect) -> SnapAssistPanel {
        let maxPanelWidth = min(520, max(340, oppositeHalfFrame.width - 36))
        let rows = max(1, Int(ceil(Double(min(candidates.count, 6)) / 2.0)))
        let panelHeight = min(oppositeHalfFrame.height - 48, CGFloat(rows) * 158 + 110)
        let panelSize = CGSize(
            width: maxPanelWidth + Self.shadowMargin * 2,
            height: max(250, panelHeight) + Self.shadowMargin * 2
        )

        let panel: SnapAssistPanel
        if let existing = self.panel {
            panel = existing
        } else {
            let created = SnapAssistPanel(
                contentRect: NSRect(origin: .zero, size: panelSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.isFloatingPanel = true
            created.level = .floating
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            created.backgroundColor = .clear
            created.isOpaque = false
            created.hasShadow = false
            created.hidesOnDeactivate = false

            resignKeyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: created,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isShowing else { return }
                    self.dismiss()
                }
            }
            self.panel = created
            panel = created
        }

        let rootView = SnapAssistView(service: self)
            .padding(Self.shadowMargin)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: panelSize)
        panel.contentView = hostingView
        panel.setContentSize(panelSize)

        let originX = (oppositeHalfFrame.midX - panelSize.width / 2).rounded()
        let originY = (oppositeHalfFrame.midY - panelSize.height / 2).rounded()
        panel.setFrameOrigin(CGPoint(x: originX, y: originY))
        return panel
    }

    private func installLocalKeyMonitor() {
        removeLocalKeyMonitor()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isShowing else { return event }
            switch event.keyCode {
            case 123: // Left
                self.moveSelection(delta: -1)
                return nil
            case 124: // Right
                self.moveSelection(delta: 1)
                return nil
            case 126: // Up
                self.moveSelection(delta: -2)
                return nil
            case 125: // Down
                self.moveSelection(delta: 2)
                return nil
            case 36, 76: // Return / Enter
                self.commitSelected()
                return nil
            case 53: // Escape
                self.dismiss()
                return nil
            default:
                // Someone who keeps typing wants their document, not the picker.
                self.dismiss()
                return nil
            }
        }
    }

    private func removeLocalKeyMonitor() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

private final class SnapAssistPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
