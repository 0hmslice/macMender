import AppKit
import SwiftUI

struct SnapAssistView: View {
    @ObservedObject var service: SnapAssistService

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityShowBorders) private var showBorders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: service.targetAction.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(service.targetAction == .rightHalf ? "Snap to Right Half" : "Snap to Left Half")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    service.dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Snap Assist")
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(service.candidates.enumerated()), id: \.element.id) { index, window in
                        card(window, at: index)
                    }
                }
                .padding(2)
            }

            HStack {
                Text("Pick a window to fill this half")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("← → move · ↵ snap · esc skip")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
        .padding(14)
        .modifier(GlassPanelSurface(
            cornerRadius: 18,
            reduceTransparency: reduceTransparency,
            strongBorder: colorSchemeContrast == .increased || showBorders
        ))
    }

    private func card(_ window: WindowSummary, at index: Int) -> some View {
        let isSelected = index == service.selectedIndex
        let appIcon = NSRunningApplication(processIdentifier: window.processIdentifier)?.icon
            ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
            ?? NSImage()

        return Button {
            service.select(index: index)
            service.commit(window)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    if let image = service.thumbnails[window.id] {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    } else {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 36, height: 36)
                    }
                }
                .frame(height: 104)

                HStack(spacing: 5) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 14, height: 14)
                    Text(window.title.isEmpty ? window.appName : window.title)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
            }
            .padding(7)
            .background(
                Color.primary.opacity(isSelected ? 0.14 : 0.04),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(isSelected ? 0.95 : 0), lineWidth: 1.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(MacMenderMotion.feedback(reduceMotion: reduceMotion), value: isSelected)
        .onHover { hovering in
            if hovering {
                service.select(index: index)
            }
        }
    }
}
