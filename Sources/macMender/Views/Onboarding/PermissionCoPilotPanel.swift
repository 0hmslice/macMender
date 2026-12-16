import AppKit
import SwiftUI

/// Non-activating floating Co-Pilot card that stays visible alongside System Settings
/// while the user clicks through macOS 27.3's System & App Protection Override flow.
/// Automatically detects when access is granted, flashes green, closes itself, and brings
/// the app window smoothly back to the front.
@MainActor
final class PermissionCoPilotController {
    static let shared = PermissionCoPilotController()

    private var panel: NSPanel?
    private var pollTask: Task<Void, Never>?
    private let state = CoPilotState()

    private init() {}

    func show(
        permissions: PermissionService,
        onReopenSettings: @escaping () -> Void,
        onGranted: @escaping () -> Void
    ) {
        pollTask?.cancel()
        state.isGranted = false

        let rootView = PermissionCoPilotView(
            state: state,
            onReopenSettings: onReopenSettings,
            onRevealInFinder: {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            },
            onClose: { [weak self] in
                self?.dismiss()
            }
        )

        let cardWidth: CGFloat = 324
        let cardHeight: CGFloat = AppIdentity.usesProtectionOverrideUI ? 296 : 210

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: cardWidth, height: cardHeight)
        hostingView.autoresizingMask = [.width, .height]

        let targetPanel: NSPanel
        if let existing = panel {
            existing.contentView = hostingView
            targetPanel = existing
        } else {
            let newPanel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: cardWidth, height: cardHeight),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isFloatingPanel = true
            newPanel.level = .floating
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.isMovableByWindowBackground = true
            newPanel.hidesOnDeactivate = false
            newPanel.contentView = hostingView
            self.panel = newPanel
            targetPanel = newPanel
        }

        // Anchor neatly in the top-right corner of the active screen so it stays beside
        // System Settings without blocking its controls.
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: visible.maxX - cardWidth - 22,
            y: visible.maxY - cardHeight - 22
        )
        targetPanel.setFrame(NSRect(origin: origin, size: NSSize(width: cardWidth, height: cardHeight)), display: false)

        targetPanel.alphaValue = 0
        targetPanel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            targetPanel.animator().alphaValue = 1
        }

        // Poll AXIsProcessTrusted() twice a second while the Co-Pilot card is open.
        // Cancels automatically on grant or dismiss (zero idle CPU afterwards).
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if AXIsProcessTrusted() {
                    permissions.refresh()
                    self?.state.isGranted = true
                    try? await Task.sleep(for: .milliseconds(900))
                    guard !Task.isCancelled else { return }
                    self?.dismiss()
                    onGranted()
                    return
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    func dismiss() {
        pollTask?.cancel()
        pollTask = nil
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                panel.orderOut(nil)
            }
        })
    }
}

@MainActor
private final class CoPilotState: ObservableObject {
    @Published var isGranted = false
}

private struct PermissionCoPilotView: View {
    @ObservedObject var state: CoPilotState
    var onReopenSettings: () -> Void
    var onRevealInFinder: () -> Void
    var onClose: () -> Void

    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if state.isGranted {
                grantedBanner
            } else {
                stepsBody
            }

            Spacer(minLength: 0)

            Divider()
                .opacity(0.45)

            footer
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    state.isGranted ? Color.green.opacity(0.55) : Color.primary.opacity(0.14),
                    lineWidth: 1
                )
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(nsImage: MacMenderBrandAssets.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text("\(appName) Setup")
                    .font(.callout.weight(.semibold))
                Text(state.isGranted ? "Access granted" : "Waiting for permission…")
                    .font(.caption2)
                    .foregroundStyle(state.isGranted ? Color.green : Color.secondary)
            }

            Spacer(minLength: 4)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close setup helper")
        }
    }

    private var grantedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text("All set!")
                    .font(.headline)
                Text("Returning you to \(appName)…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var stepsBody: some View {
        if AppIdentity.usesProtectionOverrideUI {
            VStack(alignment: .leading, spacing: 9) {
                stepLine(
                    "1",
                    title: "Click + at the bottom-left",
                    detail: "Pick \(appName) under Recently Requested (or from Applications)."
                )
                stepLine(
                    "2",
                    title: "Allow System & App Protection Override",
                    detail: "Choose Bypass / Override System Protections, tap OK on each warning, then confirm with Touch ID."
                )
                stepLine(
                    "3",
                    title: "Optional: quiet the menu bar pill",
                    detail: "Click (i) next to \(appName) if you'd like to turn off its Live Activity indicator.",
                    muted: true
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 9) {
                stepLine(
                    "1",
                    title: "Find \(appName) in Accessibility",
                    detail: "If it's missing, click + and select \(appName) from Applications."
                )
                stepLine(
                    "2",
                    title: "Turn the switch on",
                    detail: "Confirm with Touch ID — this card closes automatically once allowed."
                )
            }
        }
    }

    private func stepLine(_ number: String, title: String, detail: String, muted: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(muted ? Color.secondary.opacity(0.55) : Color.accentColor, in: Circle())
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(muted ? .secondary : .primary)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Reveal in Finder", action: onRevealInFinder)
                .buttonStyle(.link)
                .controlSize(.small)
            Spacer()
            Button("Open Settings", action: onReopenSettings)
                .controlSize(.small)
        }
    }
}
