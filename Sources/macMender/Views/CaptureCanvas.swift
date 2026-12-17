import SwiftUI
@preconcurrency import ScreenCaptureKit

/// One frozen display per panel. Dragging only moves Core Animation paths and a size label.
@MainActor
final class CaptureCanvas: NSView {
    weak var session: CaptureSession?
    let snapshot: CaptureImage
    private let photo = CALayer()
    private let shade = CAShapeLayer()
    private let outline = CAShapeLayer()
    private let focusRing = CAShapeLayer()
    private var lastWindowID: CGWindowID?
    private var lastTarget: CGRect?
    private var lastMode: CaptureMode?
    private let badge = CATextLayer()
    private var bar: NSHostingView<CaptureToolbar>!
    private var anchor: CGPoint?
    private var stroke: [CGPoint] = []
    private var penPath = CGMutablePath()
    private var labelField: NSTextField?
    private var labelOrigin = CGPoint.zero
    private var candidate: SCWindow?
    private var original: CGImage?
    private var rendered: CGImage?
    private var rendering: Task<Void, Never>?
    private var scale: CGFloat = 1
    private var viewport = CGRect.zero
    var dragging: Bool { anchor != nil }

    init(session: CaptureSession, snapshot: CaptureImage) {
        self.session = session
        self.snapshot = snapshot
        super.init(frame: CGRect(origin: .zero, size: snapshot.frame.size))
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 0.08, alpha: 1)
        photo.frame = bounds
        photo.contents = snapshot.image
        shade.frame = bounds
        shade.fillRule = .evenOdd
        shade.fillColor = CGColor(gray: 0, alpha: 0.34)
        focusRing.frame = bounds
        focusRing.lineWidth = 6
        focusRing.strokeColor = CGColor(gray: 1, alpha: 0.95)
        focusRing.fillColor = nil
        outline.frame = bounds
        outline.lineWidth = 1.5
        outline.strokeColor = CGColor(gray: 1, alpha: 1)
        outline.fillColor = nil
        badge.backgroundColor = CGColor(gray: 0.08, alpha: 0.85)
        badge.foregroundColor = CGColor(gray: 1, alpha: 1)
        badge.alignmentMode = .center
        badge.fontSize = 13
        badge.cornerRadius = 8
        badge.contentsScale = 2
        badge.isHidden = true
        for item in [photo, shade, focusRing, outline, badge] { layer?.addSublayer(item) }
        bar = NSHostingView(rootView: CaptureToolbar(session: session, finish: { [weak self] in self?.confirm($0) }))
        addSubview(bar)
        positionBar()
    }

    required init?(coder: NSCoder) { nil }

    func configureBounds(review: Bool) {
        immediate {
            layer?.cornerRadius = review ? 26 : 0
            layer?.cornerCurve = .continuous
            layer?.masksToBounds = review
            layer?.borderColor = CGColor(gray: 1, alpha: 0.18)
            layer?.borderWidth = review ? 1 : 0
            for shape in [shade, focusRing, outline] { shape.frame = bounds }
        }
    }

    private func positionBar() {
        let size = CGSize(width: min(bounds.width - 12, 960), height: original == nil ? 66 : 226)
        bar.sizingOptions = []
        bar.frame = CGRect(x: (bounds.width - size.width) / 2, y: original == nil ? 32 : 10, width: size.width, height: size.height).integral
    }

    func moveBar() {
        bar.frame.origin.y = bar.frame.minY < bounds.midY ? bounds.height - bar.frame.height - 45 : 32
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
        if !bar.isHidden { addCursorRect(bar.frame, cursor: .arrow) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var pointer: CGPoint {
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x - snapshot.frame.minX, y: point.y - snapshot.frame.minY)
    }

    private func immediate(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private func highlight(_ rect: CGRect?) {
        let mask = CGMutablePath()
        mask.addRect(bounds)
        if let rect { mask.addRect(rect) }
        shade.path = mask
        outline.path = rect.map { CGPath(rect: $0, transform: nil) }
    }

    func refresh() {
        guard let session, original == nil, !dragging else { return }
        let mode = session.mode
        var target: CGRect?
        candidate = nil
        switch mode {
        case .region: break
        case .screen, .all:
            if mode == .all || bounds.contains(pointer) { target = bounds }
        case .window:
            let top = session.frames[0].frame.maxY
            let mouse = NSEvent.mouseLocation
            let point = CGPoint(x: mouse.x, y: top - mouse.y)
            candidate = session.windows.first { $0.frame.contains(point) }
            if let rect = candidate?.frame {
                let part = CGRect(x: rect.minX - snapshot.frame.minX, y: top - rect.maxY - snapshot.frame.minY,
                                  width: rect.width, height: rect.height).intersection(bounds)
                if !part.isEmpty { target = part }
            }
        }
        guard lastTarget != target || lastMode != mode || lastWindowID != candidate?.windowID else { return }
        lastWindowID = candidate?.windowID
        lastTarget = target
        lastMode = mode
        immediate {
            badge.isHidden = true
            focusRing.path = nil
            outline.lineWidth = 1.5
            outline.strokeColor = CGColor(gray: 1, alpha: 1)
            outline.fillColor = nil
            highlight(target)
            guard let target else { return }
            let accent = NSColor.controlAccentColor
            let inset = min(3, min(target.width, target.height) / 4)
            let rect = target.insetBy(dx: inset, dy: inset)
            let radius: CGFloat = mode == .window ? 10 : 0
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            focusRing.path = path
            outline.path = path
            outline.lineWidth = 3.5
            outline.strokeColor = accent.cgColor
            outline.fillColor = accent.withAlphaComponent(0.12).cgColor
            guard target.width > 90, target.height > 50 else { return }
            let name = mode == .window ? (candidate?.owningApplication?.applicationName ?? "Window")
                : (window?.screen?.localizedName ?? "Screen")
            let title = mode == .all ? "All Screens  ·  \(name)" : name
            let width = min(bounds.width - 20, max(140, CGFloat(title.count) * 8 + 40))
            let x = min(max(10, target.midX - width / 2), bounds.width - width - 10)
            let y = min(bounds.height - 55, max(110, target.maxY - 52))
            badge.string = title
            badge.truncationMode = .end
            badge.frame = CGRect(x: x, y: y, width: width, height: 23)
            badge.isHidden = false
        }
    }

    override func rightMouseDown(with event: NSEvent) { session?.owner?.cancel() }

    override func mouseDown(with event: NSEvent) {
        guard let session, !session.rendering, !session.exporting else { return }
        if !session.editing && session.mode != .region { refresh(); confirm(); return }
        let p = convert(event.locationInWindow, from: nil)
        guard photo.frame.contains(p) else {
            if session.editing { window?.performDrag(with: event) }
            return
        }
        if session.enteringText { endText(commit: true); return }
        if session.editing && session.tool == .text { beginText(at: p); return }
        stroke.removeAll(keepingCapacity: true)
        if session.editing && session.tool == .pen {
            penPath = CGMutablePath()
            penPath.move(to: p)
        }
        anchor = p
        bar.isHidden = true
        window?.invalidateCursorRects(for: self)
    }

    private func endPoint(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max(photo.frame.minX, p.x), photo.frame.maxX),
                       y: min(max(photo.frame.minY, p.y), photo.frame.maxY))
    }

    private func box(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let anchor, let session else { return }
        let end = endPoint(event)
        immediate {
            if session.editing {
                let mark = CaptureMark(tool: session.tool, start: anchor, end: end, style: session.style)
                if session.tool == .pen {
                    stroke.append(end)
                    penPath.addLine(to: end)
                    outline.fillColor = nil
                    outline.strokeColor = mark.color
                    outline.lineWidth = session.style.width * scale * photo.frame.width / viewport.width
                    outline.lineCap = .round
                    outline.lineJoin = .round
                    outline.path = penPath.copy()
                    return
                }
                outline.strokeColor = session.tool == .crop ? CGColor(gray: 1, alpha: 1) : nil
                outline.fillColor = mark.color
                outline.path = mark.path(scale: scale * photo.frame.width / viewport.width)
            } else {
                let rect = box(anchor, end)
                highlight(rect)
                let pixels = snapshot.pixels(rect.offsetBy(dx: snapshot.frame.minX, dy: snapshot.frame.minY))
                badge.string = "\(Int(pixels.width)) × \(Int(pixels.height))"
                badge.frame = CGRect(x: min(bounds.width - 120, end.x + 14), y: max(4, end.y - 34), width: 116, height: 21)
                badge.isHidden = false
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = anchor, let session else { return }
        let end = endPoint(event)
        anchor = nil
        bar.isHidden = false
        window?.invalidateCursorRects(for: self)
        immediate {
            outline.path = nil
            badge.isHidden = true
            outline.lineWidth = 1.5
            if !session.editing { highlight(nil) }
        }
        let rect = box(start, end)
        if session.editing {
            guard session.tool == .step || session.tool == .pen ||
                    (session.tool == .arrow ? hypot(rect.width, rect.height) > 3 : min(rect.width, rect.height) >= 2) else { return }
            session.marks.append(CaptureMark(tool: session.tool, start: pixel(start), end: pixel(end),
                                             points: stroke.map { pixel($0) }, style: session.style))
            session.redoStack.removeAll()
            render()
        } else {
            guard min(rect.width, rect.height) >= 2 else { return }
            let pixels = snapshot.pixels(rect.offsetBy(dx: snapshot.frame.minX, dy: snapshot.frame.minY))
            if let image = snapshot.image.cropping(to: pixels) { session.owner?.choose(.image(image), from: self) }
        }
    }

    private func pixel(_ point: CGPoint) -> CGPoint {
        CGPoint(x: viewport.minX + (point.x - photo.frame.minX) * viewport.width / photo.frame.width,
                y: viewport.minY + (point.y - photo.frame.minY) * viewport.height / photo.frame.height)
    }

    private func beginText(at point: CGPoint) {
        let field = NSTextField()
        field.placeholderString = "Type a label"
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        labelOrigin = pixel(point)
        labelField = field
        updateLabelStyle()
        session?.enteringText = true
        addSubview(field)
        window?.makeFirstResponder(field)
    }

    func updateLabelStyle() {
        guard let field = labelField, let style = session?.style else { return }
        let font = NSFont.systemFont(ofSize: style.fontSize, weight: .semibold)
        field.font = font
        field.textColor = NSColor(cgColor: style.ink.color)
        field.drawsBackground = true
        field.backgroundColor = NSColor(cgColor: style.ink.contrast)
        let height = ceil(style.fontSize * 1.3 + 12)
        let x = photo.frame.minX + (labelOrigin.x - viewport.minX) * photo.frame.width / viewport.width
        let y = photo.frame.minY + (labelOrigin.y - viewport.minY) * photo.frame.height / viewport.height
        field.frame = CGRect(x: min(x, bounds.width - 332), y: y - height / 2, width: 320, height: height)
    }

    func endText(commit: Bool) {
        guard let field = labelField, let session else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.removeFromSuperview()
        labelField = nil
        session.enteringText = false
        if commit && !text.isEmpty {
            session.marks.append(CaptureMark(tool: .text, start: labelOrigin, end: labelOrigin, text: text, style: session.style))
            session.redoStack.removeAll()
            render()
        }
    }

    func resetSelection() {
        stop()
        original = nil
        rendered = nil
        positionBar()
        immediate {
            photo.contents = snapshot.image
            photo.frame = bounds
            outline.strokeColor = CGColor(gray: 1, alpha: 1)
            outline.fillColor = nil
        }
        window?.invalidateCursorRects(for: self)
    }

    func confirm(_ destination: CaptureDestination? = nil) {
        guard let session, !dragging, !session.rendering else { return }
        if let rendered {
            session.owner?.finish(rendered, target: destination ?? session.target)
            return
        }
        switch session.mode {
        case .region: break
        case .window:
            if let candidate { session.owner?.choose(.window(candidate), from: self) }
        case .screen: session.owner?.choose(.image(snapshot.image), from: self)
        case .all: session.owner?.choose(.all, from: self)
        }
    }

    func beginEditing(_ image: CGImage) {
        lastMode = nil
        lastTarget = nil
        focusRing.path = nil
        badge.isHidden = true
        original = image
        scale = CGFloat(snapshot.image.width) / snapshot.frame.width
        positionBar()
        window?.invalidateCursorRects(for: self)
        displayImage(image)
    }

    private func displayImage(_ image: CGImage) {
        guard let original, let session else { return }
        rendered = image
        session.dimensions = "\(image.width) × \(image.height)"
        viewport = CaptureMark.crop(session.marks, on: original)
        let area = CGRect(x: 32, y: 242, width: bounds.width - 64, height: bounds.height - 278)
        let fit = min(area.width / CGFloat(image.width), area.height / CGFloat(image.height), 2 / scale)
        let width = CGFloat(image.width) * fit, height = CGFloat(image.height) * fit
        immediate {
            shade.path = nil
            outline.path = nil
            photo.contents = image
            photo.frame = CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
        }
    }

    func render() {
        guard let original, let session else { return }
        rendering?.cancel()
        session.rendering = true
        let marks = session.marks
        rendering = Task { [weak self, weak session, scale] in
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try CaptureMark.render(marks, on: original, scale: scale)
                }.value
                guard !Task.isCancelled else { return }
                self?.displayImage(result)
                session?.rendering = false
            } catch {
                guard !Task.isCancelled else { return }
                session?.owner?.cancel()
                NSAlert(error: error).runModal()
            }
        }
    }

    func stop() { rendering?.cancel() }
}
