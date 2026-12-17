import SwiftUI

@MainActor
final class CaptureReceipt {
    private var panel: NSPanel?
    private var timer: Task<Void, Never>?

    func dismiss() {
        timer?.cancel()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func show(_ message: String, on screen: NSScreen?) {
        dismiss()
        guard let frame = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let view = NSHostingView(rootView: Label(message, systemImage: "checkmark.circle.fill")
            .font(.headline).lineLimit(1).padding(.horizontal, 20).padding(.vertical, 14)
            .modifier(GlassPanelSurface(cornerRadius: 24,
                reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
                strongBorder: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast))
            .padding(16))
        let size = view.fittingSize
        let rect = CGRect(x: frame.midX - size.width / 2, y: frame.minY + 32, width: size.width, height: size.height)
        let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.contentView = view
        panel = window
        window.orderFrontRegardless()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.dismiss() }
        }
    }
}
