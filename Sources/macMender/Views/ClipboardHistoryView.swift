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
            if service.preview, let item = service.selectedEntry {
                ClipPreview(item: item, service: service)
            } else {
                listBody
            }
            Divider().opacity(0.4)
            footer
        }
        .frame(width: 444)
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
                .foregroundStyle(SettingsSection.clipboard.tint)
            Text("Clipboard")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            Picker("Filter", selection: $service.filter) {
                ForEach(ClipFilter.allCases, id: \.self) { Text($0.rawValue) }
            }
            .labelsHidden()
            .fixedSize()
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
            NonActivatingSearchField(
                text: $service.query,
                focusRequestID: service.focusRequestID,
                placeholder: "Search copies, apps and text in images…",
                fontSize: 13,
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
                    Text(service.entries.isEmpty ? "Copy something to build your clipboard history" : "No matching clipboard entries")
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
                HStack(spacing: 10) {
                    ClipIcon(item: entry)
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
                                    .foregroundStyle(SettingsSection.clipboard.tint)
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
                        .foregroundStyle(entry.isPinned ? SettingsSection.clipboard.tint : .secondary)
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
        .contextMenu {
            Button("Preview") { service.select(index: index); service.preview = true }
            Button("Copy") { service.copyOnly(entry) }
            if entry.plain != nil {
                Button(entry.isImage ? "Paste Recognized Text" : entry.files != nil ? "Paste Paths" : "Paste as Plain Text") {
                    service.paste(entry, plain: true)
                }
            }
            Button(entry.isPinned ? "Unpin" : "Pin") { service.togglePin(entry) }
            Button("Delete", role: .destructive) { service.delete(entry) }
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
            Button(service.preview ? "Back" : "Preview  ⌘Y") { service.preview.toggle() }
                .buttonStyle(.plain)
                .disabled(service.selectedEntry == nil)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("⌘C copy   ·   ⌘P pin   ·   ⌥↵ text   ·   ↵ paste")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct ClipIcon: View {
    let item: ClipboardEntry
    var pixels = 80
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 2).resizable().scaledToFit()
            } else {
                Image(systemName: item.symbol).foregroundStyle(.secondary)
            }
        }
        .frame(width: pixels == 80 ? 36 : 390, height: pixels == 80 ? 36 : 210)
        .clipShape(.rect(cornerRadius: 6))
        .task(id: item.id) {
            image = nil
            guard item.isImage else { return }
            let result = await Task.detached(priority: .userInitiated) { [item, pixels] in
                item.thumbnail(pixels)
            }.value
            if !Task.isCancelled { image = result }
        }
    }
}

private struct ClipPreview: View {
    let item: ClipboardEntry
    @ObservedObject var service: ClipboardHistoryService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if item.isImage { ClipIcon(item: item, pixels: 900) }
                if let text = item.plain {
                    if item.isImage {
                        Button("Copy Recognized Text") { service.paste(item, plain: true, copy: true) }
                    }
                    Text(text).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
        }
        .frame(height: 306)
        .id(item.id)
    }
}
