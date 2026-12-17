import AppKit
import CryptoKit
import XCTest
@testable import macMender

final class RichClipboardTests: XCTestCase {
    @MainActor
    func testFormattedAndPlainPasteAndPrivateMarkers() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let rich = Data(#"{\rtf1\ansi\b Hello}"#.utf8)
        board.setString("Hello", forType: .string)
        board.setData(rich, forType: .rtf)
        let clip = try XCTUnwrap(ClipboardEntry.read(board, source: "Notes"))
        XCTAssertTrue(clip.write(to: board))
        XCTAssertEqual(board.data(forType: .rtf), rich)
        XCTAssertTrue(clip.write(to: board, plainText: true))
        XCTAssertEqual(board.string(forType: .string), "Hello")
        XCTAssertNil(board.data(forType: .rtf))
        board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        XCTAssertNil(ClipboardEntry.read(board, source: nil))
    }

    @MainActor
    func testFileGroupAndImage() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let files = ["a.txt", "b.txt"].map { URL(fileURLWithPath: "/tmp/" + $0) }
        board.writeObjects(files as [NSURL])
        let group = try XCTUnwrap(ClipboardEntry.read(board, source: "Finder"))
        XCTAssertEqual(group.files, files)
        XCTAssertTrue(group.write(to: board))
        XCTAssertEqual(ClipboardEntry.read(board, source: nil)?.files, files)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        board.clearContents()
        board.setData(data, forType: .png)
        let image = try XCTUnwrap(ClipboardEntry.read(board, source: nil))
        XCTAssertNotNil(image.thumbnail(4))
        XCTAssertTrue(image.write(to: board))
        XCTAssertEqual(board.data(forType: .png), data)
        XCTAssertFalse(image.write(to: board, plainText: true))
    }

    func testMigrationAttachmentsAndWrongKey() throws {
        let dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("history.json")
        let store = ClipboardHistoryStore(url: url, testKey: SymmetricKey(size: .bits256))
        let pin = ClipboardEntry(id: UUID(), content: "Private fixture", copiedAt: .now, isPinned: true, sourceAppName: nil)
        try JSONEncoder().encode([pin]).write(to: url)
        var items = try store.load()
        XCTAssertEqual(items, [pin])
        items[0].format = .html
        items[0].payload = Data("<b>Private fixture</b>".utf8)
        try store.save(items)
        XCTAssertEqual(try store.load(), items)
        XCTAssertNil(try Data(contentsOf: url).range(of: Data(pin.content.utf8)))
        let attachment = dir.appendingPathComponent("ClipboardAttachments/" + pin.id.uuidString)
        XCTAssertNil(try Data(contentsOf: attachment).range(of: Data(pin.content.utf8)))
        XCTAssertThrowsError(try ClipboardHistoryStore(url: url, testKey: SymmetricKey(size: .bits256)).load())
        try store.save([])
        XCTAssertFalse(FileManager.default.fileExists(atPath: attachment.path))
    }

    func testSelectionOnOffsetRetinaDisplay() throws {
        let image = try XCTUnwrap(CaptureImage.context(width: 200, height: 100).makeImage())
        let display = CaptureImage(frame: CGRect(x: -100, y: 50, width: 100, height: 50), image: image)
        XCTAssertEqual(display.pixels(CGRect(x: -90, y: 80, width: 20, height: 15)),
                       CGRect(x: 20, y: 10, width: 40, height: 30))
    }

    func testAllScreensAndCoverPixels() throws {
        let context = try CaptureImage.context(width: 100, height: 100)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        let image = try XCTUnwrap(context.makeImage())
        let composite = try CaptureImage.composite([
            CaptureImage(frame: CGRect(x: 0, y: 0, width: 100, height: 100), image: image),
            CaptureImage(frame: CGRect(x: -50, y: 75, width: 50, height: 50), image: image)
        ])
        XCTAssertEqual(composite.width, 300)
        XCTAssertEqual(composite.height, 250)
        let marks = [
            CaptureMark(tool: .redact, start: CGPoint(x: 50, y: 90), end: CGPoint(x: 10, y: 80)),
            CaptureMark(tool: .crop, start: CGPoint(x: 10, y: 80), end: CGPoint(x: 50, y: 90))
        ]
        let result = try CaptureMark.render(marks, on: image, scale: 1)
        XCTAssertEqual(result.width, 40)
        XCTAssertEqual(result.height, 10)
        let pixel = try CaptureImage.context(width: 1, height: 1)
        pixel.draw(result, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let bytes = try XCTUnwrap(pixel.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertEqual(Array(UnsafeBufferPointer(start: bytes, count: 4)), [0,0,0,255])
    }

    func testMarkupAndPNG() throws {
        let image = try XCTUnwrap(CaptureImage.context(width: 160, height: 100).makeImage())
        let marks = [CaptureTool.arrow, .step, .box, .highlight, .blur].map {
            CaptureMark(tool: $0, start: CGPoint(x: 12, y: 14), end: CGPoint(x: 94, y: 60))
        }
        let data = try CaptureImage.png(CaptureMark.render(marks, on: image, scale: 1))
        XCTAssertEqual(NSBitmapImageRep(data: data)?.pixelsWide, 160)
    }

    @MainActor
    func testExplicitDeliveryActions() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let folder = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = try XCTUnwrap(CaptureImage.context(width: 80, height: 60).makeImage())
        let png = try CaptureImage.png(image)
        for target in CaptureDestination.allCases {
            board.clearContents()
            board.setString("untouched", forType: .string)
            try QuickCapture.deliver(png, to: target, folder: folder, board: board)
            if target == .file {
                XCTAssertEqual(board.string(forType: .string), "untouched")
            } else {
                XCTAssertEqual(board.data(forType: .png), png)
            }
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            XCTAssertEqual(files.count, target == .clipboard ? 0 : 1)
            for url in files {
                XCTAssertEqual(try Data(contentsOf: url), png)
                try FileManager.default.removeItem(at: url)
            }
        }
        let previous = board.changeCount
        XCTAssertThrowsError(try QuickCapture.deliver(png, to: .both, folder: folder.appendingPathComponent("missing"), board: board))
        XCTAssertEqual(previous, board.changeCount)
    }

    func testFreehandAndTextAreFlattenedIntoExport() throws {
        let image = try XCTUnwrap(CaptureImage.context(width: 320, height: 160).makeImage())
        let original = try CaptureImage.png(image)
        let origin = CGPoint(x: 20, y: 40)
        let stroke = CaptureMark(tool: .pen, start: origin, end: CGPoint(x: 200, y: 30),
                                 points: [CGPoint(x: 80, y: 90), CGPoint(x: 150, y: 10)])
        XCTAssertTrue(stroke.path(scale: 1).contains(CGPoint(x: 80, y: 90)))
        let label = CaptureMark(tool: .text, start: origin, end: origin, text: "Review this")
        for mark in [stroke, label] {
            let result = try CaptureMark.render([mark], on: image, scale: 1)
            XCTAssertNotEqual(try CaptureImage.png(result), original)
            XCTAssertEqual(result.width, image.width)
        }
    }

    func testDrawingStyleIsStoredPerMarkAndScaled() throws {
        var style = CaptureStyle(tool: .pen)
        style.ink = .green
        style.width = 8
        let start = CGPoint(x: 20, y: 20)
        let end = CGPoint(x: 100, y: 20)
        let pen = CaptureMark(tool: .pen, start: start, end: end, style: style)
        style.ink = .purple
        style.width = 2
        XCTAssertEqual(pen.color, CaptureInk.green.color)
        XCTAssertEqual(pen.path(scale: 2).boundingBoxOfPath.height, 16, accuracy: 0.01)
        let box = CaptureMark(tool: .box, start: start, end: CGPoint(x: 60, y: 60), style: style)
        XCTAssertEqual(box.path(scale: 2).boundingBoxOfPath.width, 44, accuracy: 0.01)
        let arrow = CaptureMark(tool: .arrow, start: start, end: end, style: style)
        XCTAssertTrue(arrow.path(scale: 1).contains(CGPoint(x: 40, y: 20.5)))
        XCTAssertFalse(arrow.path(scale: 1).contains(CGPoint(x: 40, y: 22)))
        XCTAssertEqual(try JSONDecoder().decode(CaptureStyle.self, from: JSONEncoder().encode(style)), style)
    }

    func testColourOpacityAndLabelSize() throws {
        var style = CaptureStyle(tool: .text)
        style.ink = .blue
        let center = CGPoint(x: 40, y: 80)
        let image = try XCTUnwrap(CaptureImage.context(width: 400, height: 160).makeImage())
        let small = CaptureMark(tool: .text, start: center, end: center, text: "Notes", style: style)
        style.fontSize = 42
        let large = CaptureMark(tool: .text, start: center, end: center, text: "Notes", style: style)
        let first = try CaptureImage.png(CaptureMark.render([small], on: image, scale: 1))
        let second = try CaptureImage.png(CaptureMark.render([large], on: image, scale: 1))
        XCTAssertNotEqual(first, second)
        for ink in CaptureInk.allCases {
            style.ink = ink
            XCTAssertEqual(CaptureMark(tool: .redact, start: .zero, end: center, style: style).color.alpha, 1)
            XCTAssertEqual(CaptureMark(tool: .highlight, start: .zero, end: center, style: style).color.alpha, 0.48, accuracy: 0.001)
        }
    }
}
