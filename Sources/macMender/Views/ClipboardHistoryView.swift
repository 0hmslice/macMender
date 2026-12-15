import AppKit
import SwiftUI

struct ClipboardHistoryView: View {
    @ObservedObject var service: ClipboardHistoryService

    @State private var hoveredID: UUID?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityShowBorders) private var showBorders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.4)
            searchBar
            Divider().opacity(0.35)
            listBody
            Divider().opacity(0.4)
            footer
        }
        .frame(width: 368)
        .modifier(GlassPanelSurface(
            cornerRadius: 16,
            reduceTransparency: reduceTransparency,
            strongBorder: colorSchemeContrast == .increased || showBorders
        ))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.teal)
            Text("Clipboard")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            if service.entries.contains(where: { !$0.isPinned }) {
                Button("Clear") {
                    service.clearUnpinned()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.tertiary)
            ClipboardSearchField(
                text: $service.query,
                focusRequestID: service.focusRequestID,
                placeholder: "Filter clipboard…",
                onMoveUp: { service.moveSelection(delta: -1) },
                onMoveDown: { service.moveSelection(delta: 1) },
                onSubmit: { service.pasteSelected() },
                onCancel: { service.dismiss() }
            )
            .frame(height: 20)
            if !service.query.isEmpty {
                Button {
                    service.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var listBody: some View {
        let items = service.filteredEntries
        return Group {
            if items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    Text(service.entries.isEmpty ? "Copy text to build your clipboard history" : "No matching clipboard entries")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 300)
                .padding(.horizontal, 20)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                                row(entry, at: index)
                                    .id(entry.id)
                            }
                        }
                        .padding(8)
                    }
                    .frame(height: 306)
                    .onChange(of: service.keyboardNavigationID) {
                        guard let selected = service.selectedEntry else { return }
                        withAnimation(MacMenderMotion.feedback(reduceMotion: reduceMotion)) {
                            proxy.scrollTo(selected.id, anchor: .center)
                        }
                    }
                    .onChange(of: service.focusRequestID) {
                        hoveredID = nil
                        if let first = items.first {
                            proxy.scrollTo(first.id, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    private func row(_ entry: ClipboardEntry, at index: Int) -> some View {
        let isSelected = index == service.selectedIndex
        let isHovered = hoveredID == entry.id && !isSelected
        return HStack(alignment: .top, spacing: 8) {
            Button {
                service.select(index: index)
                service.paste(entry)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.previewText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 6) {
                        if entry.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.teal)
                        }
                        if entry.isURL {
                            Text("Link")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.blue)
                        }
                        if let app = entry.sourceAppName {
                            Text(app)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        Text(entry.copiedAt, style: .relative)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(spacing: 4) {
                Button {
                    service.togglePin(entry)
                } label: {
                    Image(systemName: entry.isPinned ? "pin.slash" : "pin")
                        .font(.system(size: 11))
                        .foregroundStyle(entry.isPinned ? .teal : .secondary)
                }
                .buttonStyle(.plain)
                .help(entry.isPinned ? "Unpin" : "Pin")

                Button {
                    service.delete(entry)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Delete")
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            Color.primary.opacity(isSelected ? 0.12 : (isHovered ? 0.08 : 0.04)),
            in: RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: MacMenderRadius.content, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isSelected ? 0.85 : 0), lineWidth: 1.5)
        }
        .onHover { hovering in
            if hovering {
                hoveredID = entry.id
            } else if hoveredID == entry.id {
                hoveredID = nil
            }
        }
    }

    private var footer: some View {
        HStack {
            Text(service.shortcut.displaySymbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("↑ ↓ select · ↵ paste · esc close")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct ClipboardSearchField: NSViewRepresentable {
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
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = placeholder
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
        var parent: ClipboardSearchField
        var lastFocusRequestID: Int = -1

        init(parent: ClipboardSearchField) {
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
            case #selector(NSResponder.moveDown(_:)):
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
