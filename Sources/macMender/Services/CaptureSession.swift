import AppKit
@preconcurrency import ScreenCaptureKit

enum CaptureSource {
    case image(CGImage)
    case all
    case window(SCWindow)
}

private final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class CaptureSession: ObservableObject {
    weak var owner: QuickCapture?
    let frames: [CaptureImage]
    let windows: [SCWindow]
    private var panels: [CapturePanel] = []
    private var monitor: Any?
    weak var editor: CaptureCanvas?
    @Published var mode: CaptureMode
    let target: CaptureDestination
    @Published var enteringText = false
    @Published var exporting = false
    @Published var issue: String?
    @Published var dimensions = ""
    @Published var editing = false
    @Published var tool = CaptureTool.arrow
    @Published private var styles: [String: CaptureStyle] = UserDefaults.standard.data(forKey: "capture.styles")
        .flatMap { try? JSONDecoder().decode([String: CaptureStyle].self, from: $0) } ?? [:]

    var style: CaptureStyle {
        get { styles[tool.rawValue] ?? CaptureStyle(tool: tool) }
        set {
            styles[tool.rawValue] = newValue
            UserDefaults.standard.set(try? JSONEncoder().encode(styles), forKey: "capture.styles")
            if enteringText { editor?.updateLabelStyle() }
        }
    }

    @Published var marks: [CaptureMark] = []
    @Published var redoStack: [CaptureMark] = []
    @Published var rendering = false

    init(owner: QuickCapture, frames: [CaptureImage], windows: [SCWindow]) {
        self.owner = owner
        self.frames = frames
        // ScreenCaptureKit supplies the capture handles. Hit-test in the window server’s front-to-back order.
        let candidates = windows.filter { $0.windowLayer == 0 && $0.frame.width > 12 && $0.frame.height > 12 }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        if let ordered = list as? [[String: Any]] {
            let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.windowID, $0) })
            self.windows = ordered.compactMap { item in
                guard let id = item[kCGWindowNumber as String] as? CGWindowID,
                      (item[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
                return byID[id]
            }
        } else {
            self.windows = candidates
        }
        mode = owner.mode
        tool = owner.initialTool
        target = owner.destination
    }

    var canvases: [CaptureCanvas] { panels.compactMap { $0.contentView as? CaptureCanvas } }

    func present() {
        for frame in frames {
            let panel = CapturePanel(contentRect: frame.frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.hidesOnDeactivate = false
            panel.hasShadow = false
            panel.acceptsMouseMovedEvents = true
            panel.isReleasedWhenClosed = false
            panel.contentView = CaptureCanvas(session: self, snapshot: frame)
            panel.setFrame(frame.frame, display: false)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        let current = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels.first
        current?.makeKey()
        canvases.forEach { $0.refresh() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved]) { [weak self] event in
            guard let self else { return event }
            if event.type == .mouseMoved {
                if !self.editing && (self.mode == .screen || self.mode == .window) {
                    self.canvases.forEach { $0.refresh() }
                }
                return event
            }
            if self.editing && event.window !== self.editor?.window { return event }
            return self.handle(event) ? nil : event
        }
    }

    func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        for panel in panels {
            (panel.contentView as? CaptureCanvas)?.stop()
            panel.orderOut(nil)
            panel.contentView = nil
        }
        panels.removeAll()
    }

    func select(_ newMode: CaptureMode) {
        mode = newMode
        canvases.forEach { $0.refresh() }
    }

    nonisolated static func editorFrame(in visible: CGRect) -> CGRect {
        let width = min(1180, visible.width * 0.85)
        let height = min(920, visible.height * 0.88)
        return CGRect(x: visible.midX - width / 2, y: visible.midY - height / 2,
                      width: width, height: height).integral
    }

    func edit(_ image: CGImage, on canvas: CaptureCanvas) {
        editor = canvas
        editing = true
        for panel in panels where panel !== canvas.window { panel.orderOut(nil) }
        guard let window = canvas.window else { return }
        let visible = window.screen?.visibleFrame ?? canvas.snapshot.frame
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.setFrame(Self.editorFrame(in: visible), display: false)
        canvas.configureBounds(review: true)
        window.makeKeyAndOrderFront(nil)
        canvas.beginEditing(image)
    }

    func reselect() {
        guard !exporting, let canvas = editor else { return }
        canvas.window?.level = .screenSaver
        canvas.window?.hasShadow = false
        canvas.window?.setFrame(canvas.snapshot.frame, display: false)
        canvas.configureBounds(review: false)
        canvas.resetSelection()
        editor = nil
        editing = false
        marks.removeAll()
        redoStack.removeAll()
        rendering = false
        issue = nil
        tool = owner?.initialTool ?? .arrow
        for panel in panels { panel.orderFrontRegardless() }
        canvas.window?.makeKey()
        select(mode)
    }

    func undo(redo: Bool = false) {
        if redo {
            guard let mark = redoStack.popLast() else { return }
            marks.append(mark)
        } else {
            guard let mark = marks.popLast() else { return }
            redoStack.append(mark)
        }
        editor?.render()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let canvas = editor ?? canvases.first(where: { $0.snapshot.frame.contains(NSEvent.mouseLocation) }) else {
            owner?.cancel()
            return true
        }
        if exporting { return true }
        if enteringText {
            if event.keyCode == 53 { canvas.endText(commit: false); return true }
            if [36, 76].contains(event.keyCode), canvas.window?.firstResponder is NSTextView,
               (canvas.window?.firstResponder as? NSTextView)?.hasMarkedText() != true {
                canvas.endText(commit: true)
                return true
            }
            return false
        }
        if event.keyCode == 53 { owner?.cancel(); return true }
        if canvas.dragging { return true }
        if event.keyCode == 48 { if !editing { canvas.moveBar() }; return true }
        if event.keyCode == 36 || event.keyCode == 76 { canvas.confirm(); return true }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if editing {
            if key == "z", event.modifierFlags.contains(.command) { undo(redo: event.modifierFlags.contains(.shift)) }
            if event.modifierFlags.contains(.command) {
                if key == "c" { canvas.confirm(.clipboard) }
                if key == "s" { canvas.confirm(event.modifierFlags.contains(.option) ? .both : .file) }
                return true
            }
            if key == "t" { tool = .text }
            if key == "d" { tool = .pen }
            if let i = Int(key), (1...CaptureTool.allCases.count).contains(i) { tool = CaptureTool.allCases[i - 1] }
        } else {
            switch key {
            case " ": select(mode == .region ? .window : .region)
            case "1": select(.region)
            case "2": select(.window)
            case "3": select(.screen)
            case "4": select(.all)
            default: break
            }
        }
        return true
    }
}
