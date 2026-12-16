import AppKit
import SwiftUI

struct LauncherPanelView: View {
    @ObservedObject var service: LauncherService

    @State private var hoveredID: String?
    @State private var listHeight: CGFloat = maximumListHeight

    private static let maximumListHeight: CGFloat = 336

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityShowBorders) private var showBorders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var isEmptyQuery: Bool {
        service.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider().opacity(0.45)

            if service.needsAccessibilityPermission, !isEmptyQuery {
                accessibilityBanner
                Divider().opacity(0.35)
            } else if let statusMessage = service.statusMessage {
                statusBanner(statusMessage)
                Divider().opacity(0.35)
            }

            resultsList
            Divider().opacity(0.4)
            footer
        }
        .frame(width: 588)
        .modifier(GlassPanelSurface(
            cornerRadius: 18,
            reduceTransparency: reduceTransparency,
            strongBorder: colorSchemeContrast == .increased || showBorders
        ))
        // The window keeps its size; the glass hugs the results and stays put at the top.
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            NonActivatingSearchField(
                text: $service.query,
                focusRequestID: service.focusRequestID,
                placeholder: "Search apps, clipboard, math, or commands…",
                fontSize: 17,
                onMoveUp: { service.moveSelection(delta: -1) },
                onMoveDown: { service.moveSelection(delta: 1) },
                onSubmit: { service.executeSelected() },
                onCancel: { service.dismiss() }
            )
            .frame(height: 24)

            if !service.query.isEmpty {
                Button {
                    service.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
            Text("Grant Accessibility permission to snap windows or auto-paste.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button("Grant Access") {
                service.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.08))
    }

    private func statusBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
    }

    private var resultsList: some View {
        Group {
            if service.results.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    Text("No matching apps or commands")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: !isEmptyQuery) {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(service.results.enumerated()), id: \.element.id) { index, item in
                                if let headerTitle = sectionHeaderTitle(for: item, at: index) {
                                    Text(headerTitle)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.tertiary)
                                        .textCase(.uppercase)
                                        .padding(.horizontal, 10)
                                        .padding(.top, index == 0 ? 2 : 8)
                                        .padding(.bottom, 2)
                                }
                                row(for: item, at: index)
                                    .id(item.id)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
                    }
                    .frame(height: min(max(listHeight, 1), Self.maximumListHeight))
                    // Scroll ONLY on explicit keyboard Up/Down navigation — never on hover or pointer rest.
                    .onChange(of: service.keyboardNavigationID) {
                        guard let selected = service.selectedItem else { return }
                        withAnimation(MacMenderMotion.feedback(reduceMotion: reduceMotion)) {
                            proxy.scrollTo(selected.id, anchor: .center)
                        }
                    }
                    // Snap cleanly to top when reopened or query changes without fighting the user.
                    .onChange(of: service.focusRequestID) {
                        hoveredID = nil
                        if let first = service.results.first {
                            proxy.scrollTo(first.id, anchor: .top)
                        }
                    }
                    .onChange(of: service.query) {
                        hoveredID = nil
                        if let first = service.results.first {
                            proxy.scrollTo(first.id, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    private func sectionHeaderTitle(for item: LauncherItem, at index: Int) -> String? {
        guard isEmptyQuery else { return nil }
        if index == 0 {
            if case .app = item { return "Your Apps" }
        }
        if case .quickAction = item {
            if index == 0 { return "Quick Access" }
            if case .app = service.results[index - 1] {
                return "Quick Access"
            }
        }
        return nil
    }

    private func row(for item: LauncherItem, at index: Int) -> some View {
        let isSelected = index == service.selectedIndex
        let isHovered = hoveredID == item.id && !isSelected

        return Button {
            service.select(index: index)
            service.execute(item)
        } label: {
            HStack(spacing: 11) {
                itemIcon(item)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    if case .quickAction(_, _, let badge) = item, let badge {
                        Text(badge)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color.primary.opacity(0.07), in: Capsule())
                    } else if !isEmptyQuery {
                        Text(item.categoryLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(isSelected ? .primary : .tertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color.primary.opacity(isSelected ? 0.11 : 0.05), in: Capsule())
                    }

                    if index < 9 {
                        Text(isSelected ? "↵" : "⌘\(index + 1)")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(isSelected ? .primary : .tertiary)
                            .frame(minWidth: 22, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Color.primary.opacity(isSelected ? 0.12 : (isHovered ? 0.055 : 0)),
                in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(isSelected ? 0.85 : 0), lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredID = item.id
            } else if hoveredID == item.id {
                hoveredID = nil
            }
        }
    }

    @ViewBuilder
    private func itemIcon(_ item: LauncherItem) -> some View {
        switch item {
        case .calculation:
            badgeIcon(systemName: "equal.square.fill", tint: .green)
        case .openURL:
            badgeIcon(systemName: "globe", tint: .blue)
        case .quickAction(let action, _, _):
            let tint: Color = switch action {
            case .clipboardHistory: SettingsSection.clipboard.tint
            case .macMenderSettings: .blue
            case .lockScreen: .orange
            case .sleepMac: .indigo
            }
            badgeIcon(systemName: action.symbolName, tint: tint)
        case .clipboardSnippet:
            badgeIcon(systemName: "doc.on.clipboard", tint: SettingsSection.clipboard.tint)
        case .snap(let action):
            badgeIcon(systemName: action.symbolName, tint: .accentColor)
        case .webSearch:
            badgeIcon(systemName: "magnifyingglass", tint: .secondary)
        case .app(let app):
            Image(nsImage: service.appCatalog.icon(for: app))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        }
    }

    private func badgeIcon(systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(AppIdentity.displayName) · \(service.launcherShortcut.displaySymbol)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("⌘1–9 quick open   ·   ↑ ↓ move   ·   ↵ run   ·   esc close")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}
