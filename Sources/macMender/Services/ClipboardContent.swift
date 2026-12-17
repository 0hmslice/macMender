import AppKit
import Vision

enum ClipFilter: String, CaseIterable {
    case all = "All", pins = "Pinned", text = "Text", links = "Links", images = "Images", files = "Files"
}

extension ClipboardEntry {
    enum Format: String, Codable {
        case png, tiff, rtf, html
        var type: NSPasteboard.PasteboardType {
            switch self {
            case .png: .png
            case .tiff: .tiff
            case .rtf: .rtf
            case .html: .html
            }
        }
    }

    var isImage: Bool { format == .png || format == .tiff }
    var kind: ClipFilter { isImage ? .images : files != nil ? .files : isURL ? .links : .text }
    var symbol: String {
        if isImage { return "photo" }
        if files != nil { return "doc.on.doc" }
        if isURL { return "link" }
        return format == nil ? "text.alignleft" : "doc.richtext"
    }
    var plain: String? { isImage ? recognizedText : files?.map(\.path).joined(separator: "\n") ?? content }
    var size: Int { (payload?.count ?? 0) + content.utf8.count + (recognizedText?.utf8.count ?? 0) }
    func matches(_ needle: String) -> Bool {
        [content, sourceAppName, recognizedText].contains { $0?.localizedStandardContains(needle) == true }
    }

    @MainActor
    static func read(_ board: NSPasteboard, source: String?) -> Self? {
        let limit = 16 * 1024 * 1024
        guard let items = board.pasteboardItems, !items.isEmpty,
              items.allSatisfy({ ClipboardHistoryService.concealedTypes.isDisjoint(with: $0.types) }) else { return nil }
        func entry(_ text: String) -> Self {
            Self(id: UUID(), content: text, copiedAt: Date(), isPinned: false, sourceAppName: source)
        }
        if items.first?.types.contains(.fileURL) == true {
            let urls = items.compactMap { $0.string(forType: .fileURL).flatMap { URL(string: $0) } }
            guard urls.count == items.count, urls.allSatisfy(\.isFileURL), urls.count <= 1000 else { return nil }
            var result = entry(urls.map(\.lastPathComponent).joined(separator: ", "))
            result.files = urls
            return result
        }
        for type in [Format.png, .tiff] {
            guard let data = board.data(forType: type.type), data.count <= limit,
                  let image = CGImageSourceCreateWithData(data as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [String: Any],
                  let w = props[kCGImagePropertyPixelWidth as String] as? Int,
                  let h = props[kCGImagePropertyPixelHeight as String] as? Int else { continue }
            var result = entry("Image · \(w) × \(h)")
            result.format = type
            result.payload = data
            return result
        }
        guard let text = board.string(forType: .string) ?? board.string(forType: .URL),
              text.utf8.count <= 524288, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var result = entry(text)
        for type in [Format.rtf, .html] {
            if let data = board.data(forType: type.type), data.count <= limit {
                result.format = type
                result.payload = data
                break
            }
        }
        return result
    }

    @MainActor
    func write(to board: NSPasteboard, plainText: Bool = false) -> Bool {
        if plainText {
            guard let plain else { return false }
            board.clearContents()
            return board.setString(plain, forType: .string)
        }
        if let files {
            board.clearContents()
            return board.writeObjects(files as [NSURL])
        }
        let item = NSPasteboardItem()
        if !isImage { item.setString(content, forType: .string) }
        if let format, let payload { item.setData(payload, forType: format.type) }
        board.clearContents()
        return board.writeObjects([item])
    }

    func thumbnail(_ pixels: Int) -> CGImage? {
        guard isImage, let payload, let source = CGImageSourceCreateWithData(payload as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
    }

    func scan() -> String? {
        guard let image = thumbnail(2400) else { return nil }
        let request = VNRecognizeTextRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        return lines.isEmpty ? nil : String(lines.joined(separator: "\n").prefix(32000))
    }
}
