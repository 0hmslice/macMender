import SwiftUI

struct CaptureToolbar: View {
    @ObservedObject var session: CaptureSession
    let finish: (CaptureDestination) -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityShowBorders) private var borders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: String?

    var body: some View {
        VStack(spacing: 9) {
            if session.editing {
                if let issue = session.issue {
                    Text(issue).lineLimit(2).foregroundStyle(.white)
                } else {
                    Text(hint).font(.callout).foregroundStyle(.white.opacity(0.82))
                }
                Group {
                    if session.tool.hasColor {
                        CaptureStyleControls(session: session)
                            .modifier(CaptureBarSurface(opaque: opaque, borders: borders))
                    } else {
                        Color.clear.frame(width: 1)
                    }
                }
                .frame(height: 42)
                HStack(spacing: 4) {
                    if session.enteringText {
                        Button("Cancel") { session.editor?.endText(commit: false) }
                        Button("Add Text") { session.editor?.endText(commit: true) }
                            .buttonStyle(.borderedProminent)
                    } else {
                        ForEach(Array(CaptureTool.allCases.enumerated()), id: \.element) { i, tool in
                            control(tool.rawValue, tool.symbol, key: tool == .text ? "T" : tool == .pen ? "D" : String(i + 1),
                                    selected: session.tool == tool, labeled: tool == .blur || tool == .redact) {
                                session.tool = tool
                            }
                        }
                        divider
                        control("Undo", "arrow.uturn.backward", key: "⌘Z") { session.undo() }
                            .disabled(session.marks.isEmpty)
                        control("Redo", "arrow.uturn.forward", key: "⇧⌘Z") { session.undo(redo: true) }
                            .disabled(session.redoStack.isEmpty)
                    }
                }
                .modifier(CaptureBarSurface(opaque: opaque, borders: borders))
                .zIndex(1)
                HStack(spacing: 8) {
                    control("Cancel", "xmark", key: "Esc") { session.owner?.cancel() }
                    control("Reselect", "viewfinder", key: "", labeled: true) { session.reselect() }
                    divider
                    ForEach([CaptureDestination.file, .both, .clipboard], id: \.self) { destination in
                        let primary = destination == session.target
                        Button {
                            finish(destination)
                        } label: {
                            HStack(spacing: 6) {
                                Text(destination.action)
                                if primary { Image(systemName: "return").font(.caption) }
                            }.font(.system(size: 13, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(primary ? Color.accentColor : Color.secondary.opacity(0.35))
                        .controlSize(.large)
                        .help(destination == .clipboard ? "Copy to Clipboard  ⌘C" :
                              "Save in \(session.owner?.folder.path ?? "")  \(destination == .file ? "⌘S" : "⌥⌘S")")
                    }
                }
                .disabled(session.enteringText || session.rendering)
                .zIndex(2)
                .modifier(CaptureBarSurface(opaque: opaque, borders: borders))
            } else {
                HStack(spacing: 4) {
                    control("Cancel", "xmark", key: "Esc") { session.owner?.cancel() }
                    divider
                    ForEach(Array(CaptureMode.allCases.enumerated()), id: \.element) { index, mode in
                        control(mode.label, mode.symbol, key: String(index + 1), selected: session.mode == mode, labeled: true) {
                            session.select(mode)
                        }
                    }
                }
                .modifier(CaptureBarSurface(opaque: opaque, borders: borders))
                .overlay(alignment: .top) {
                    if session.mode != .region && hovered == nil {
                        Text(session.mode == .all ? "Click to review all screens" :
                             session.mode == .screen ? "Click a screen to capture it" : "Click a window to capture it")
                            .font(.callout.weight(.medium)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.black.opacity(0.75), in: Capsule())
                            .offset(y: -38).allowsHitTesting(false)
                    }
                }
            }
        }
        .disabled(session.exporting)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hint: String {
        if session.exporting { return "Finishing…" }

        if session.enteringText { return "Return adds your text. Esc cancels the label." }
        return "\(session.dimensions)   ·   \(session.tool.instruction)   ·   Save to \(session.owner?.folder.lastPathComponent ?? "Desktop")"
    }

    private var divider: some View { Divider().frame(height: 24).padding(.horizontal, 3) }

    private func helpText(for title: String) -> String {
        if let tool = CaptureTool(rawValue: title) { return tool.instruction }
        switch title {
        case "Undo": return "Remove the last edit"
        case "Redo": return "Restore the last edit"
        case "Cancel": return "Close without copying or saving"
        case "Reselect": return "Discard edits and choose another area"
        case "Window": return "Point at a window, then click"
        case "Screen": return "Point at a display, then click"
        case "All Screens": return "Combine all displays in one image"
        default: return "Drag to capture an area"
        }
    }

    private func toolHint(_ title: String, key: String) -> some View {
        HStack(spacing: 8) {
            Text(title).fontWeight(.semibold)
            Text(helpText(for: title)).foregroundStyle(.white.opacity(0.85))
            if !key.isEmpty {
                Text(key).fontWeight(.medium).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.16), in: .rect(cornerRadius: 5))
            }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(.horizontal, 12).frame(height: 34)
        .background(.black.opacity(0.94), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.24)) }
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func control(_ title: String, _ icon: String, key: String, selected: Bool = false,
                         labeled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 16, weight: .medium)).frame(width: 20)
                    .scaleEffect(hovered == title && !reduceMotion ? 1.12 : 1)
                if labeled { Text(title).font(.system(size: 13, weight: .medium)) }
            }
            .padding(.horizontal, labeled ? 12 : 9)
            .frame(height: 38)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Color.accentColor : hovered == title ? Color.primary.opacity(0.1) : .clear, in: Capsule())
            .contentShape(Capsule())
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = title } else if hovered == title { hovered = nil }
        }
        .overlay(alignment: .bottom) {
            if hovered == title {
                toolHint(title, key: key).offset(y: -46)
            }
        }
        .zIndex(hovered == title ? 1 : 0)
        .accessibilityLabel(title)
        .accessibilityHint(helpText(for: title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(key.isEmpty ? title : "\(title)  \(key)")
    }
}

private extension CaptureTool {
    var instruction: String {
        switch self {
        case .text: "Click to add a text label"
        case .pen: "Drag to draw freehand"
        case .step: "Click to add a numbered marker"
        case .redact: "Drag to hide details with a solid colour"
        case .blur: "Soften an area. Use Cover for secrets."
        case .arrow: "Drag toward the point of interest"
        case .box: "Drag to outline an area"
        case .highlight: "Drag to add a translucent highlight"
        case .crop: "Drag around the part you want to keep"
        }
    }
}

private struct CaptureBarSurface: ViewModifier {
    let opaque: Bool
    let borders: Bool
    func body(content: Content) -> some View {
        content.padding(8).fixedSize()
            .modifier(GlassPanelSurface(cornerRadius: 28, reduceTransparency: opaque, strongBorder: borders))
    }
}

private struct CaptureStyleControls: View {
    @ObservedObject var session: CaptureSession

    var body: some View {
        HStack(spacing: 5) {
            ForEach(CaptureInk.allCases, id: \.self) { ink in
                let selected = ink == session.style.ink
                Button {
                    session.style.ink = ink
                } label: {
                    Circle()
                        .fill(Color(cgColor: ink.color))
                        .overlay { Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 1) }
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color(cgColor: ink.contrast))
                            }
                        }
                        .frame(width: 22, height: 22)
                        .padding(2)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ink.rawValue.capitalized)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(ink.rawValue.capitalized)
            }
            if session.tool.hasStroke || session.tool == .text {
                let text = session.tool == .text
                let label = text ? "Text size" : "Thickness"
                let value = text ? $session.style.fontSize : $session.style.width
                Divider().frame(height: 20).padding(.horizontal, 6)
                Image(systemName: text ? "textformat.size" : "lineweight")
                    .frame(width: 22).accessibilityHidden(true)
                Slider(value: value, in: text ? 10...64 : 1...16, step: 1)
                    .frame(width: 112)
                    .accessibilityLabel(label)
                    .help(label)
                Text("\(Int(value.wrappedValue)) pt")
                    .font(.callout.monospacedDigit())
                    .frame(width: 42, alignment: .trailing)
            }
        }
        .padding(.horizontal, 4)
    }
}
