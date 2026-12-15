import AppKit
import SwiftUI

struct LauncherPanelView: View {
    @ObservedObject var service: LauncherService

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityShowBorders) private var showBorders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider().opacity(0.45)

            if service.needsAccessibilityPermission {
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
        .frame(width: 592)
        .modifier(GlassPanelSurface(
            cornerRadius: 18,
            reduceTransparency: reduceTransparency,
            strongBorder: colorSchemeContrast == .increased || showBorders
        ))
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            LauncherSearchField(
                text: $service.query,
                focusRequestID: service.focusRequestID,
                placeholder: "Search apps, math, or snap active window…",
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
            Text("Grant Accessibility permission to snap the active window.")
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
                    Text("No matching apps or window actions")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 312)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(Array(service.results.enumerated()), id: \.element.id) { index, item in
                                row(for: item, at: index)
                                    .id(item.id)
                            }
                        }
                        .padding(8)
                    }
                    .frame(height: 312)
                    .onChange(of: service.selectedIndex) {
                        guard let selected = service.selectedItem else { return }
                        withAnimation(MacMenderMotion.feedback(reduceMotion: reduceMotion)) {
                            proxy.scrollTo(selected.id, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func row(for item: LauncherItem, at index: Int) -> some View {
        let isSelected = index == service.selectedIndex
        return Button {
            service.select(index: index)
            service.execute(item)
        } label: {
            HStack(spacing: 12) {
                itemIcon(item)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if case .app(let app) = item, app.isRunning {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                        }
                    }
                    Text(item.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Text(item.categoryLabel)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isSelected ? .primary : .tertiary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Color.primary.opacity(isSelected ? 0.12 : 0.06),
                        in: Capsule()
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                Color.primary.opacity(isSelected ? 0.12 : 0),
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
                service.select(index: index)
            }
        }
    }

    @ViewBuilder
    private func itemIcon(_ item: LauncherItem) -> some View {
        switch item {
        case .calculation:
            Image(systemName: "equal.square.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.mint)
                .frame(width: 28, height: 28)
                .background(Color.mint.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        case .snap(let action):
            Image(systemName: action.symbolName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        case .app(let app):
            Image(nsImage: service.appCatalog.icon(for: app))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("macMender Launcher · \(service.launcherShortcut.displaySymbol)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("↑ ↓ navigate   ·   ↵ run   ·   esc dismiss")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}

/// AppKit NSTextField wrapper that reliably claims first responder inside a `.nonactivatingPanel`
/// without activating macMender or stealing focus from the frontmost app.
private struct LauncherSearchField: NSViewRepresentable {
    @Binding var text: String
    var focusRequestID: Int
    var placeholder: String
    var onMoveUp: () -> Void
    var onMoveDown: () -> Void
    var onSubmit: () -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 17, weight: .regular)
        field.placeholderString = placeholder
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if context.coordinator.lastFocusRequestID != focusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: LauncherSearchField
        var lastFocusRequestID: Int = -1

        init(parent: LauncherSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMoveUp()
                return true
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertTab(_:)):
                parent.onMoveDown()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}
