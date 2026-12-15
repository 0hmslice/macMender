import AppKit
import SwiftUI

struct PermissionDragToAddGuide: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animateArrow = false
    private var appName: String { AppIdentity.displayName }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            wideLayout
            compactLayout
        }
        .onAppear {
            guard !reduceMotion else { return }
            animateArrow = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                animateArrow = true
            }
        }
    }

    private var wideLayout: some View {
        HStack(alignment: .center, spacing: MacMenderSpacing.section) {
            guideVisuals
                .frame(minWidth: 380)

            instructions
                .frame(minWidth: 230, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: MacMenderSpacing.section) {
            guideVisuals
            instructions
        }
    }

    private var guideVisuals: some View {
        HStack(alignment: .center, spacing: MacMenderSpacing.standard) {
            DraggableAppTile()
            arrow
            PrivacyListMockup()
        }
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .center)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right")
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: 24)
            .offset(x: reduceMotion ? 0 : (animateArrow ? 0 : -8))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.55), value: animateArrow)
            .accessibilityHidden(true)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: MacMenderSpacing.small) {
            NumberedInstruction(number: 1, title: "Open the right Privacy & Security pane from \(appName).")
            NumberedInstruction(number: 2, title: "Look for \(appName) in the permission list.")
            NumberedInstruction(number: 3, title: "If \(appName) is not listed, click + and select it, or drag the tile into the list.")
            NumberedInstruction(number: 4, title: "Turn the toggle on — \(appName) detects it automatically.")
            Button("Reveal \(appName) in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            }
            .controlSize(.small)
            .padding(.top, 2)
        }
    }
}

private struct DraggableAppTile: View {
    private var appURL: URL {
        Bundle.main.bundleURL
    }

    private var appName: String {
        AppIdentity.displayName
    }

    private var appIcon: NSImage {
        NSWorkspace.shared.icon(forFile: appURL.path)
    }

    var body: some View {
        VStack(spacing: MacMenderSpacing.small) {
            Image(nsImage: appIcon)
                .resizable()
                .frame(width: 58, height: 58)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)

            Text(appName)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text("Drag into System Settings")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 8)
        .frame(width: 166, height: 146)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .stroke(Color(nsColor: .separatorColor), style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
        }
        .contentShape(.rect)
        .onDrag {
            NSItemProvider(object: appURL as NSURL)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(appName) app, draggable into the macOS permission list")
        .accessibilityHint("Drag this app into Privacy & Security if macOS allows it")
    }
}

private struct PrivacyListMockup: View {
    private var appName: String { AppIdentity.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: MacMenderSpacing.small) {
            Text("Privacy & Security")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            PrivacyMockRow(title: "Finder", enabled: true)
            PrivacyMockRow(title: appName, enabled: false, highlighted: true)
            PrivacyMockRow(title: "Other App", enabled: true)
            Text("Add \(appName) here")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.top, 2)
        }
        .padding(MacMenderSpacing.standard)
        .frame(width: 166)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .stroke(Color.accentColor.opacity(0.24), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example Privacy and Security list with \(appName) highlighted")
    }
}

private struct PrivacyMockRow: View {
    var title: String
    var enabled: Bool
    var highlighted: Bool = false

    var body: some View {
        HStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(highlighted ? Color.accentColor.opacity(0.40) : .secondary.opacity(0.25))
                .frame(width: 18, height: 18)
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer()
            Capsule()
                .fill(enabled ? Color.green.opacity(0.75) : .secondary.opacity(0.25))
                .frame(width: 28, height: 16)
        }
    }
}

private struct NumberedInstruction: View {
    var number: Int
    var title: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MacMenderSpacing.small) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(title)")
    }
}
