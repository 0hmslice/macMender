import SwiftUI

/// Places each control where `ControlPanelLayout` packs it.
struct ControlPanelGrid<Content: View>: View {
    var items: [ControlPanelItem]
    @ViewBuilder var content: (ControlPanelItem) -> Content

    var layout: ControlPanelLayout { ControlPanelLayout(items) }

    var body: some View {
        let layout = self.layout
        ZStack(alignment: .topLeading) {
            ForEach(items) { item in
                if let frame = layout.frames[item.control] {
                    content(item)
                        .frame(width: frame.width, height: frame.height)
                        .modifier(ControlPanelRowEntrance(row: Int(frame.minY / (ControlPanelLayout.cell + ControlPanelLayout.gap))))
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
        .frame(width: ControlPanelLayout.width, height: layout.height, alignment: .topLeading)
    }
}

/// Add, remove, resize, and drag the controls, right where they are used.
struct ControlPanelEditor: View {
    @Binding var items: [ControlPanelItem]
    var available: [ControlPanelControl]
    var glass: Namespace.ID
    var done: () -> Void
    /// Draws a control as it looks in the panel.
    var content: (ControlPanelItem) -> AnyView

    private struct Drag: Equatable {
        var control: ControlPanelControl
        var start: CGRect
        var translation: CGSize
    }

    @State private var drag: Drag?
    /// The order while dragging, saved when the control is dropped.
    @State private var draft: [ControlPanelItem]?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: [ControlPanelItem] { (draft ?? items).filter { available.contains($0.control) } }
    private var missing: [ControlPanelControl] {
        available.filter { control in !items.contains { $0.control == control } }
    }

    var body: some View {
        VStack(spacing: ControlPanelLayout.gap) {
            if shown.isEmpty {
                Text("Add a control from below.")
                    .font(.system(size: 13))
                    .controlPanelGlow(.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: ControlPanelLayout.cell)
                    .controlPanelGlass(radius: 26, id: "empty", in: glass)
            }
            ControlPanelGrid(items: shown) { item in
                editable(item).zIndex(drag?.control == item.control ? 1 : 0)
            }
            if !missing.isEmpty { gallery }
            HStack(spacing: ControlPanelLayout.gap) {
                if items != ControlPanelItem.default {
                    ControlPanelPill("Reset") { change { $0 = ControlPanelItem.default } }
                        .controlPanelGlass(radius: ControlPanelPill.height / 2, id: "reset", in: glass)
                }
                ControlPanelPill("Done", action: done)
                    .keyboardShortcut(.defaultAction)
                    .controlPanelGlass(radius: ControlPanelPill.height / 2, id: "edit", in: glass)
            }
        }
        .overlay(alignment: .top) {
            ControlPanelGrid(items: shown) { badges(for: $0) }
        }
    }

    private func change(_ edit: (inout [ControlPanelItem]) -> Void) {
        withAnimation(animation) { edit(&items) }
    }

    private var animation: Animation? { reduceMotion ? nil : .snappy(duration: 0.28) }

    // MARK: Controls in the panel

    private func editable(_ item: ControlPanelItem) -> some View {
        let isDragged = drag?.control == item.control
        return content(item)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .controlPanelGlass(radius: item.radius, id: item.control.rawValue, in: glass)
            .contentShape(.rect(cornerRadius: item.radius))
            .gesture(dragGesture(for: item))
            .scaleEffect(isDragged ? 1.05 : 1)
            .offset(dragOffset(for: item))
    }

    private func badges(for item: ControlPanelItem) -> some View {
        Color.clear
            .overlay(alignment: .topLeading) {
                badge("minus", label: "Remove \(item.control.title)") {
                    change { $0.removeAll { $0.control == item.control } }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !item.control.isSlider {
                    badge(
                        item.isWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                        label: item.isWide ? "Make \(item.control.title) small" : "Make \(item.control.title) wide"
                    ) {
                        change { items in
                            guard let index = items.firstIndex(where: { $0.control == item.control }) else { return }
                            items[index].isWide.toggle()
                        }
                    }
                }
            }
            .opacity(drag?.control == item.control ? 0 : 1)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(item.control.title)
            .accessibilityAction(named: "Move Earlier") { move(item, by: -1) }
            .accessibilityAction(named: "Move Later") { move(item, by: 1) }
    }

    private func badge(_ symbolName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: symbolName == "minus" ? 11 : 9, weight: .bold))
                .foregroundStyle(.black.opacity(0.75))
                .frame(width: 20, height: 20)
                .background(.white.opacity(0.95), in: .circle)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .contentShape(.circle)
        }
        .buttonStyle(ControlPanelButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }

    private func move(_ item: ControlPanelItem, by distance: Int) {
        change { items in
            guard let index = items.firstIndex(of: item), items.indices.contains(index + distance) else { return }
            items.swapAt(index, index + distance)
        }
    }

    // MARK: Dragging

    private func dragGesture(for item: ControlPanelItem) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                guard let start = drag?.start ?? ControlPanelLayout(shown).frames[item.control] else { return }
                drag = Drag(control: item.control, start: start, translation: value.translation)
                let order = ControlPanelLayout.moving(
                    item.control,
                    toward: CGPoint(x: start.midX + value.translation.width, y: start.midY + value.translation.height),
                    in: shown
                )
                if order != shown { withAnimation(animation) { draft = order } }
            }
            .onEnded { _ in
                // Controls this Mac cannot show keep their place at the end.
                let hidden = items.filter { !available.contains($0.control) }
                withAnimation(animation) {
                    if let draft { items = draft + hidden }
                    draft = nil
                    drag = nil
                }
            }
    }

    /// Keeps the control under the pointer while the space reserved for it moves around.
    private func dragOffset(for item: ControlPanelItem) -> CGSize {
        guard let drag, drag.control == item.control, let frame = ControlPanelLayout(shown).frames[item.control] else { return .zero }
        return CGSize(
            width: drag.start.minX + drag.translation.width - frame.minX,
            height: drag.start.minY + drag.translation.height - frame.minY
        )
    }

    // MARK: Controls that can be added

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add Controls").font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: ControlPanelLayout.columns), spacing: 10) {
                ForEach(missing) { control in
                    Button { change { $0.append(ControlPanelItem(control: control)) } } label: {
                        VStack(spacing: 4) {
                            ControlPanelIcon(symbolName: control.symbolName, size: 17)
                                .frame(width: 42, height: 42)
                                .background(.white.opacity(0.25), in: .circle)
                            Text(control.title)
                                .font(.system(size: 10))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(ControlPanelButtonStyle())
                    .accessibilityLabel("Add \(control.title)")
                }
            }
        }
        .padding(14)
        .controlPanelGlass(radius: 26, id: "gallery", in: glass)
    }
}

private extension ControlPanelControl {
    var symbolName: String {
        switch self {
        case .wifi: "wifi"
        case .bluetooth: ControlPanelIcon.bluetooth
        case .battery: "battery.75percent"
        case .keepAwake: SettingsSection.keepAwake.symbolName
        case .display: "sun.max.fill"
        case .sound: "speaker.wave.2.fill"
        case .darkMode: "circle.lefthalf.filled"
        case .nightShift: "sun.horizon.fill"
        case .microphone: "mic.fill"
        case .screenshot: "camera.viewfinder"
        case .lockScreen: "lock.fill"
        case .launcher: SettingsSection.launcher.symbolName
        case .clipboard: SettingsSection.clipboard.symbolName
        case .dockPreviews: SettingsSection.dockPreviews.symbolName
        case .windowSwitcher: SettingsSection.windowSwitcher.symbolName
        }
    }
}
