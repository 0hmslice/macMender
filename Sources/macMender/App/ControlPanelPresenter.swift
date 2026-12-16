import AppKit
import SwiftUI

/// Shows the control panel under a menu bar item, the way macOS shows its own: no arrow, lined up
/// with the item, and gone as soon as you click anywhere else.
@MainActor
final class ControlPanelPresenter {
    /// Space around the controls for their shadows.
    private static let shadowMargin: CGFloat = 24
    private static let edgeMargin: CGFloat = 10
    private static let menuBarGap: CGFloat = 8
    /// Room for every control at its widest. The window never changes size, so nothing jumps as
    /// controls open.
    private static let maximumHeight: CGFloat = 780

    private let width: CGFloat
    private let accessibilityLabel: String

    init(width: CGFloat = ControlPanelLayout.width, accessibilityLabel: String = "Controls") {
        self.width = width
        self.accessibilityLabel = accessibilityLabel
    }

    var onOpen: (() -> Void)?
    var onClose: (() -> Void)?
    private var panel: ControlPanelWindow?
    private var shade: ControlPanelShade?
    private var monitors: [Any] = []
    private var lastClose = Date.distantPast

    /// Clicking the item again closes the panel.
    func toggle(_ content: some View, below anchor: NSRect, on screen: NSScreen?) {
        if panel != nil {
            close()
        } else if Date().timeIntervalSince(lastClose) > 0.4 {
            // The same click can already have closed the panel, because it landed outside it.
            show(content, below: anchor, on: screen)
        }
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        lastClose = Date()
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        fade(panel, to: 0) { [shade] in
            shade?.orderOut(nil)
            panel.orderOut(nil)
            panel.contentView = nil
        }
        if let shade { fade(shade, to: 0) }
        shade = nil
        onClose?()
    }

    func show(_ content: some View, below anchor: NSRect, on screen: NSScreen?) {
        guard panel == nil, let screen = screen ?? NSScreen.main else { return }
        onOpen?()
        let margin = Self.shadowMargin
        let x = min(anchor.minX - 10, screen.frame.maxX - width - Self.edgeMargin)
        let top = min(anchor.minY, screen.visibleFrame.maxY) - Self.menuBarGap
        let height = min(Self.maximumHeight, top - screen.visibleFrame.minY - Self.edgeMargin)
        let size = NSSize(width: width + margin * 2, height: height + margin * 2)
        let origin = NSPoint(x: max(screen.frame.minX + Self.edgeMargin, x) - margin, y: top + margin - size.height)

        let panel = ControlPanelWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // The glass has its own shadow; one around the whole window would outline its empty part.
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.onCancel = { [weak self] in self?.close() }
        let shade = ControlPanelShade(around: panel.frame)
        panel.contentView = NSHostingView(rootView: content
            .modifier(ControlPanelEntrance(anchor: UnitPoint(x: (anchor.midX - origin.x - margin) / width, y: 0)))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shade.cover(height: $0, below: margin) }
            .padding(margin)
            .frame(width: size.width, height: size.height, alignment: .top))
        panel.setAccessibilityLabel(accessibilityLabel)

        self.panel = panel
        self.shade = shade
        shade.alphaValue = 0
        panel.alphaValue = 0
        shade.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
        fade(shade, to: 1)
        fade(panel, to: 1)
        closeOnClicks(outside: panel)
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, completion: (@MainActor @Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { completion?() }
        }
    }

    private func closeOnClicks(outside panel: NSPanel) {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            },
            NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self, weak panel] event in
                MainActor.assumeIsolated {
                    if event.window !== panel { self?.close() }
                }
                return event
            }
        ].compactMap { $0 }
    }
}

private final class ControlPanelWindow: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
