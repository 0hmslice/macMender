import AppKit
import Carbon
@preconcurrency import ScreenCaptureKit

extension CustomHotkey {
    static let defaultCapture = CustomHotkey(keyCode: UInt32(kVK_ANSI_S), carbonModifiers: UInt32(controlKey | cmdKey))
}

enum CaptureMode: String, CaseIterable {
    case region = "Selection", window = "Window", screen = "Main display", all = "All Screens"
    var label: String { self == .screen ? "Screen" : rawValue }
    var symbol: String {
        switch self {
        case .region: "viewfinder"
        case .window: "macwindow"
        case .screen: "display"
        case .all: "display.2"
        }
    }
}

enum CaptureDestination: String, CaseIterable {
    case clipboard = "Clipboard", file = "PNG file", both = "Both"

    var action: String {
        switch self {
        case .clipboard: "Copy"
        case .file: "Save"
        case .both: "Copy & Save"
        }
    }

    func confirmation(folder: URL) -> String {
        switch self {
        case .clipboard: "Copied to Clipboard"
        case .file: "Saved to \(folder.lastPathComponent)"
        case .both: "Copied and saved to \(folder.lastPathComponent)"
        }
    }
}

@MainActor
final class QuickCapture: ObservableObject {
    private let hotkey: GlobalHotkeyService
    private let id: UInt32 = 3
    private var active = false
    private var session: CaptureSession?
    private var task: Task<Void, Never>?
    private var displayObserver: Any?
    private let receipt = CaptureReceipt()
    @Published private(set) var registered = false
    @Published var enabled = UserDefaults.standard.bool(forKey: "capture.enabled") {
        didSet { UserDefaults.standard.set(enabled, forKey: "capture.enabled"); update() }
    }
    @Published var shortcut = UserDefaults.standard.data(forKey: "capture.shortcut")
        .flatMap { try? JSONDecoder().decode(CustomHotkey.self, from: $0) } ?? .defaultCapture {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "capture.shortcut")
            update()
        }
    }
    @Published var mode = CaptureMode(rawValue: UserDefaults.standard.string(forKey: "capture.mode") ?? "") ?? .region {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "capture.mode") }
    }
    @Published var initialTool = CaptureTool(rawValue: UserDefaults.standard.string(forKey: "capture.initialTool") ?? "") ?? .arrow {
        didSet { UserDefaults.standard.set(initialTool.rawValue, forKey: "capture.initialTool") }
    }
    @Published var destination = CaptureDestination(rawValue: UserDefaults.standard.string(forKey: "capture.destination") ?? "") ?? .clipboard {
        didSet { UserDefaults.standard.set(destination.rawValue, forKey: "capture.destination") }
    }
    @Published var folder = UserDefaults.standard.url(forKey: "capture.folder") ?? URL.desktopDirectory {
        didSet { UserDefaults.standard.set(folder, forKey: "capture.folder") }
    }

    init(hotkey: GlobalHotkeyService) { self.hotkey = hotkey }

    func start() {
        guard !active else { return }
        active = true
        update()
    }

    func stop() {
        active = false
        update()
        cancel()
    }

    private func update() {
        if !enabled { cancel() }
        hotkey.unregister(id: id)
        registered = active && enabled && !shortcut.isUsedByMacOS &&
            hotkey.register(id: id, keyCode: shortcut.keyCode, modifiers: shortcut.carbonModifiers) { [weak self] in
                self?.capture()
            }
    }

    func capture() {
        guard active, enabled else { return }
        if session != nil { return }
        receipt.dismiss()
        guard task == nil else { return }
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.cancel() } }
        run {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            var frames: [CaptureImage] = []
            for screen in NSScreen.screens {
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
                guard let display = content.displays.first(where: { $0.displayID == id }) else {
                    throw CocoaError(.fileReadUnknown)
                }
                let config = SCStreamConfiguration()
                config.showsCursor = false
                config.width = Int(screen.frame.width * screen.backingScaleFactor)
                config.height = Int(screen.frame.height * screen.backingScaleFactor)
                let image = try await SCScreenshotManager.captureImage(
                    contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: config)
                try Task.checkCancellation()
                frames.append(CaptureImage(frame: screen.frame, image: image))
            }
            guard !frames.isEmpty else { throw CocoaError(.fileReadUnknown) }
            let picker = CaptureSession(owner: self, frames: frames, windows: content.windows)
            self.session = picker
            picker.present()
        }
    }

    func choose(_ source: CaptureSource, from canvas: CaptureCanvas) {
        guard task == nil, let session else { return }
        run {
            let image: CGImage
            switch source {
            case .image(let result): image = result
            case .all:
                let frames = session.frames
                image = try await Task.detached { try CaptureImage.composite(frames) }.value
            case .window(let window):
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let config = SCStreamConfiguration()
                config.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
                config.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
                config.showsCursor = false
                config.ignoreShadowsSingleWindow = true
                image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            }
            try Task.checkCancellation()
            session.edit(image, on: canvas)
        }
    }

    func finish(_ image: CGImage, target: CaptureDestination) {
        guard task == nil, let session else { return }
        session.exporting = true
        session.issue = nil
        let screen = session.editor?.window?.screen
        let folder = folder
        run {
            do {
                let data = try await Task.detached(priority: .userInitiated) { try CaptureImage.png(image) }.value
                try Task.checkCancellation()
                try Self.deliver(data, to: target, folder: folder, board: .general)
                self.closePicker()
                self.receipt.show(target.confirmation(folder: folder), on: screen)
            } catch {
                guard !Task.isCancelled else { return }
                session.exporting = false
                session.issue = error.localizedDescription
            }
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        task = Task {
            do { try await work() }
            catch {
                guard !Task.isCancelled else { return }
                cancel()
                let alert = NSAlert(error: error)
                alert.messageText = "Couldn’t complete capture"
                alert.runModal()
            }
            if !Task.isCancelled { task = nil }
        }
    }

    private func closePicker() {
        session?.close()
        session = nil
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }
        displayObserver = nil
    }

    func cancel() {
        task?.cancel()
        task = nil
        closePicker()
    }

    static func deliver(_ data: Data, to target: CaptureDestination, folder: URL, board: NSPasteboard) throws {
        if target != .clipboard {
            let stamp = Date().ISO8601Format().replacingOccurrences(of: ":", with: "-")
            let file = folder.appendingPathComponent("Snip \(stamp) \(UUID().uuidString.prefix(5)).png")
            try data.write(to: file, options: .withoutOverwriting)
        }
        if target != .file {
            board.clearContents()
            guard board.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
        }
    }
}
