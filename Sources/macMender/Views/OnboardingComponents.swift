import AppKit
import SwiftUI

/// Adaptive permission walkthrough:
/// - On macOS 27.3+: shows the exact System & App Protection Override (+ -> Recently Requested) flow
///   with a clear, honest explanation of macOS's warning and an animated mockup matching System Settings.
/// - On macOS 14-27.2: shows the native Finder-style draggable app icon tile into the Accessibility list.
struct PermissionOnboardingGuide: View {
    var openSettingsAction: () -> Void

    var body: some View {
        if AppIdentity.usesProtectionOverrideUI {
            ProtectionOverrideOnboardingGuide(openSettingsAction: openSettingsAction)
        } else {
            PermissionDragToAddGuide(
                targetPaneName: "Accessibility",
                openSettingsAction: openSettingsAction
            )
        }
    }
}

// MARK: - macOS 27.3+ System & App Protection Override Guide

private struct ProtectionOverrideOnboardingGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var openSettingsAction: () -> Void

    @State private var demoStep = 0 // 0 = click +, 1 = pick Recently Requested, 2 = granted
    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Transparent plain-English explanation + single zero-friction CTA
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Allow \(appName) in 3 quick clicks")
                        .font(.headline)
                    Text("macOS 27.3 shows a strong warning here because window snapping, Dock previews, and ⌥ Tab need to see and move windows across your apps. \(appName) runs 100% locally — nothing is recorded or sent off your Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button("Open Settings…") {
                    openSettingsAction()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 18) {
                    stepsColumn
                        .frame(minWidth: 250, maxWidth: .infinity, alignment: .leading)
                    ProtectionOverrideMockup(step: demoStep)
                }
                VStack(alignment: .leading, spacing: 14) {
                    stepsColumn
                    ProtectionOverrideMockup(step: demoStep)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(.vertical, 2)

            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Tip: Click (i) next to \(appName) afterwards if you'd like to turn off the menu bar Live Activity indicator.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                .buttonStyle(.link)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 6)
        .task(id: reduceMotion) {
            guard !reduceMotion else {
                demoStep = 2
                return
            }
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.25)) { demoStep = 0 }
                try? await Task.sleep(for: .milliseconds(1300))
                withAnimation(.easeInOut(duration: 0.25)) { demoStep = 1 }
                try? await Task.sleep(for: .milliseconds(1500))
                withAnimation(.easeInOut(duration: 0.25)) { demoStep = 2 }
                try? await Task.sleep(for: .milliseconds(1700))
            }
        }
    }

    private var stepsColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            stepRow(
                number: 1,
                title: "Click Open Settings…",
                detail: "Registers \(appName) in Recently Requested and opens System & App Protection Override.",
                active: demoStep == 0
            )
            stepRow(
                number: 2,
                title: "Click + at the bottom of the list",
                detail: "Pick \(appName) right from Recently Requested — no need to browse Finder.",
                active: demoStep == 1
            )
            stepRow(
                number: 3,
                title: "Choose Allow System & App Protection Override",
                detail: "Confirm with Touch ID or your password. Onboarding detects it automatically.",
                active: demoStep == 2
            )
        }
    }

    private func stepRow(number: Int, title: String, detail: String, active: Bool) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(active ? Color.accentColor : Color.secondary.opacity(0.45), in: Circle())
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(active ? .primary : .secondary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: active)
    }
}

private struct ProtectionOverrideMockup: View {
    var step: Int
    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header bar matching macOS 27.3 System Settings
            HStack(spacing: 5) {
                Circle().fill(Color.red.opacity(0.65)).frame(width: 7, height: 7)
                Circle().fill(Color.yellow.opacity(0.65)).frame(width: 7, height: 7)
                Circle().fill(Color.green.opacity(0.65)).frame(width: 7, height: 7)
                Spacer(minLength: 4)
                Text("System & App Protection Override")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.top, 9)
            .padding(.bottom, 7)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                mockRow(title: "Terminal.app", showWarning: true, highlighted: false)

                if step == 2 {
                    mockRow(title: "\(appName).app", showWarning: true, highlighted: true, showAppIcon: true)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if step == 1 {
                    // Recently Requested popover preview
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently Requested")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Image(nsImage: MacMenderBrandAssets.applicationIconImage)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 16, height: 16)
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                            Text(appName)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text("Select")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor, in: Capsule())
                        }
                    }
                    .padding(7)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.accentColor.opacity(0.45), lineWidth: 1)
                    }
                    .transition(.opacity)
                } else {
                    mockRow(title: "Other App.app", showWarning: true, highlighted: false)
                }

                Spacer(minLength: 4)

                // Bottom + / - bar matching macOS 27.3 System Settings
                HStack(spacing: 8) {
                    Text("+")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(step == 0 ? .white : .secondary)
                        .frame(width: 22, height: 18)
                        .background(
                            step == 0 ? Color.accentColor : Color.secondary.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                        .scaleEffect(step == 0 ? 1.12 : 1.0)
                    Text("−")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if step == 2 {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    } else if step == 0 {
                        Text("Click +")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 222, height: 162, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .stroke(
                    step == 2 ? Color.green.opacity(0.55) : Color.accentColor.opacity(0.32),
                    lineWidth: step == 2 ? 1.5 : 1
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of System and App Protection Override in System Settings showing how to click plus and select \(appName)")
    }

    private func mockRow(title: String, showWarning: Bool, highlighted: Bool, showAppIcon: Bool = false) -> some View {
        HStack(spacing: 7) {
            if showAppIcon {
                Image(nsImage: MacMenderBrandAssets.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.secondary.opacity(0.24))
                    .frame(width: 18, height: 18)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10.5, weight: highlighted ? .semibold : .regular))
                    .lineLimit(1)
                if showWarning {
                    HStack(spacing: 3) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.red)
                        Text("Control your entire Mac")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "info.circle")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            highlighted ? Color.green.opacity(0.12) : Color.clear,
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
    }
}

// MARK: - macOS 14-27.2 Native Drag-to-Accessibility Guide

/// Interactive visual guide showing how to drag the app icon directly from Onboarding
/// into System Settings -> Privacy & Security -> Accessibility on macOS 14-27.2.
struct PermissionDragToAddGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var targetPaneName: String = "Accessibility"
    var openSettingsAction: (() -> Void)? = nil

    @State private var animationPhase: CGFloat = 0
    @State private var isDemoToggleOn = false

    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Drag \(appName) straight into \(targetPaneName)")
                        .font(.headline)
                    Text("Open \(targetPaneName) in System Settings, then drag the icon below directly into the app list.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if let openSettingsAction {
                    Button("Open \(targetPaneName)") {
                        openSettingsAction()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                }
            }

            ViewThatFits(in: .horizontal) {
                stageVisuals
                VStack(spacing: 12) {
                    stageVisuals
                }
            }

            HStack(spacing: 16) {
                stepPill(number: "1", text: "Open \(targetPaneName)")
                stepPill(number: "2", text: "Drag icon into list")
                stepPill(number: "3", text: "Turn switch on")
                Spacer(minLength: 0)
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                .buttonStyle(.link)
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 6)
        .task(id: reduceMotion) {
            guard !reduceMotion else {
                animationPhase = 1
                isDemoToggleOn = true
                return
            }
            while !Task.isCancelled {
                animationPhase = 0
                isDemoToggleOn = false
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 1.05)) {
                    animationPhase = 1
                }
                try? await Task.sleep(for: .milliseconds(1100))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    isDemoToggleOn = true
                }
                try? await Task.sleep(for: .milliseconds(1400))
            }
        }
    }

    private var stageVisuals: some View {
        HStack(alignment: .center, spacing: 16) {
            DraggableAppTile()

            dragMotionTrack

            PrivacyListMockup(
                paneName: targetPaneName,
                isDropped: animationPhase > 0.85,
                isToggledOn: isDemoToggleOn
            )
        }
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .center)
        .padding(.vertical, 6)
    }

    private var dragMotionTrack: some View {
        ZStack {
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule()
                        .fill(Color.accentColor.opacity(0.32))
                        .frame(width: 7, height: 2.5)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.accentColor.opacity(0.75))
            }

            if !reduceMotion {
                Image(nsImage: MacMenderBrandAssets.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .offset(x: -30 + (animationPhase * 60), y: -sin(animationPhase * .pi) * 10)
                    .opacity(animationPhase > 0.05 && animationPhase < 0.96 ? 0.92 : 0)
            }
        }
        .frame(width: 74, height: 48)
        .accessibilityHidden(true)
    }

    private func stepPill(number: String, text: String) -> some View {
        HStack(spacing: 5) {
            Text(number)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Color.accentColor, in: Circle())
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DraggableAppTile: View {
    @State private var isHovered = false
    private var appName: String { AppIdentity.displayName }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                        .stroke(
                            isHovered ? Color.accentColor.opacity(0.75) : Color(nsColor: .separatorColor),
                            style: StrokeStyle(lineWidth: isHovered ? 1.5 : 1, dash: [6, 5])
                        )
                }

            VStack(spacing: 7) {
                NativeAppDragView(appURL: Bundle.main.bundleURL)
                    .frame(width: 68, height: 68)
                    .scaleEffect(isHovered ? 1.04 : 1.0)
                    .animation(.easeOut(duration: 0.16), value: isHovered)

                Text(appName)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Label("Drag me", systemImage: "hand.draw")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .allowsHitTesting(false)

            NativeAppDragSurface(appURL: Bundle.main.bundleURL)
        }
        .frame(width: 176, height: 150)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(appName) app icon, draggable into macOS Privacy and Security")
        .accessibilityHint("Drag this tile directly into System Settings to grant access")
    }
}

private struct NativeAppDragView: NSViewRepresentable {
    let appURL: URL

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.image = NSWorkspace.shared.icon(forFile: appURL.path)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.wantsLayer = true
        view.layer?.shadowColor = NSColor.black.cgColor
        view.layer?.shadowOpacity = 0.18
        view.layer?.shadowRadius = 6
        view.layer?.shadowOffset = CGSize(width: 0, height: -3)
        return view
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {
        nsView.image = NSWorkspace.shared.icon(forFile: appURL.path)
    }
}

private struct NativeAppDragSurface: NSViewRepresentable {
    let appURL: URL

    func makeNSView(context: Context) -> DraggableBundleNSView {
        DraggableBundleNSView(appURL: appURL)
    }

    func updateNSView(_ nsView: DraggableBundleNSView, context: Context) {
        nsView.appURL = appURL
    }
}

private final class DraggableBundleNSView: NSView, NSDraggingSource {
    var appURL: URL
    private var mouseDownPoint: NSPoint?
    private var hasStartedDrag = false

    init(appURL: URL) {
        self.appURL = appURL
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        hasStartedDrag = false
        NSCursor.closedHand.push()
    }

    override func mouseUp(with event: NSEvent) {
        NSCursor.pop()
        mouseDownPoint = nil
        hasStartedDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !hasStartedDrag else { return }
        let current = convert(event.locationInWindow, from: nil)
        if let start = mouseDownPoint, hypot(current.x - start.x, current.y - start.y) < 3 {
            return
        }
        hasStartedDrag = true
        NSCursor.pop()

        let draggingItem = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        let iconSize = NSSize(width: 64, height: 64)
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = iconSize
        let dragOrigin = NSPoint(x: current.x - iconSize.width / 2, y: current.y - iconSize.height / 2)
        draggingItem.setDraggingFrame(NSRect(origin: dragOrigin, size: iconSize), contents: icon)

        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : .generic
    }
}

private struct PrivacyListMockup: View {
    var paneName: String
    var isDropped: Bool
    var isToggledOn: Bool

    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Circle().fill(Color.red.opacity(0.65)).frame(width: 7, height: 7)
                Circle().fill(Color.yellow.opacity(0.65)).frame(width: 7, height: 7)
                Circle().fill(Color.green.opacity(0.65)).frame(width: 7, height: 7)
                Spacer(minLength: 4)
                Text(paneName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.bottom, 2)

            PrivacyMockRow(title: "Finder", enabled: true)
            PrivacyMockRow(
                title: appName,
                enabled: isToggledOn,
                highlighted: true,
                showIcon: isDropped || isToggledOn
            )
            PrivacyMockRow(title: "Other App", enabled: true)

            Text(isToggledOn ? "Allowed ✓" : "Drop \(appName) here")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isToggledOn ? Color.green : Color.accentColor)
                .padding(.top, 2)
        }
        .padding(12)
        .frame(width: 190, height: 150, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .stroke(
                    isToggledOn ? Color.green.opacity(0.55) : Color.accentColor.opacity(isDropped ? 0.65 : 0.28),
                    lineWidth: isDropped || isToggledOn ? 1.5 : 1
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("System Settings \(paneName) list showing where to drop \(appName)")
    }
}

private struct PrivacyMockRow: View {
    var title: String
    var enabled: Bool
    var highlighted: Bool = false
    var showIcon: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if highlighted && showIcon {
                Image(nsImage: MacMenderBrandAssets.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(highlighted ? Color.accentColor.opacity(0.32) : .secondary.opacity(0.22))
                    .frame(width: 16, height: 16)
            }
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            ZStack(alignment: enabled ? .trailing : .leading) {
                Capsule()
                    .fill(enabled ? Color.accentColor : .secondary.opacity(0.26))
                    .frame(width: 26, height: 14)
                Circle()
                    .fill(.white)
                    .frame(width: 11, height: 11)
                    .padding(1.5)
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: enabled)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(
            highlighted ? Color.accentColor.opacity(0.10) : Color.clear,
            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
        )
    }
}
