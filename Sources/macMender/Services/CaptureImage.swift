import AppKit
import ImageIO
import CoreImage
import CoreText
import UniformTypeIdentifiers

struct CaptureImage: Sendable {
    let frame: CGRect
    let image: CGImage

    // AppKit has a bottom-left origin. Image crops start at the top left.
    func pixels(_ rect: CGRect) -> CGRect {
        let x = CGFloat(image.width) / frame.width
        let y = CGFloat(image.height) / frame.height
        let part = rect.intersection(frame)
        guard !part.isNull else { return .null }
        return CGRect(x: (part.minX - frame.minX) * x, y: (frame.maxY - part.maxY) * y,
                      width: part.width * x, height: part.height * y).integral
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }

    static func composite(_ frames: [Self]) throws -> CGImage {
        if frames.count == 1 { return frames[0].image }
        let bounds = frames.reduce(CGRect.null) { $0.union($1.frame) }
        guard !bounds.isEmpty else { throw CocoaError(.fileReadUnknown) }
        let scale = frames.map { CGFloat($0.image.width) / $0.frame.width }.max() ?? 1
        let context = try context(width: Int(ceil(bounds.width * scale)), height: Int(ceil(bounds.height * scale)))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.minX, y: -bounds.minY)
        for frame in frames { context.draw(frame.image, in: frame.frame) }
        guard let result = context.makeImage() else { throw CocoaError(.fileReadUnknown) }
        return result
    }

    static func context(width: Int, height: Int) throws -> CGContext {
        guard width > 0, height > 0, width <= 80_000_000 / height,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileReadTooLarge) }
        return context
    }

    static func png(_ image: CGImage) throws -> Data {
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return bytes as Data
    }
}

enum CaptureTool: String, CaseIterable {
    case arrow = "Arrow", box = "Box", highlight = "Highlight", step = "Step", blur = "Blur", redact = "Cover", crop = "Crop", text = "Text", pen = "Draw"

    var hasStroke: Bool { self == .pen || self == .box || self == .arrow }
    var hasColor: Bool { hasStroke || self == .highlight || self == .step || self == .text || self == .redact }

    var symbol: String {
        switch self {
        case .text: "textformat"
        case .pen: "pencil.and.scribble"
        case .box: "rectangle"
        case .step: "1.circle"
        case .blur: "square.grid.3x3.fill"
        case .crop: "crop"
        case .arrow: "arrow.up.right"
        case .highlight: "highlighter"
        case .redact: "rectangle.fill"
        }
    }
}

enum CaptureInk: String, CaseIterable, Codable, Sendable {
    case red, orange, yellow, green, blue, purple, white, black

    // Store actual sRGB colours. The exported PNG should not depend on macOS appearance.
    var color: CGColor {
        let hex: Int = switch self {
        case .red: 0xff3b30
        case .orange: 0xff9500
        case .yellow: 0xffd60a
        case .green: 0x30d158
        case .blue: 0x007aff
        case .purple: 0xbf5af2
        case .white: 0xffffff
        case .black: 0x000000
        }
        return CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                       blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    var contrast: CGColor {
        switch self {
        case .white, .green, .yellow, .orange, .red: CGColor(gray: 0, alpha: 1)
        default: CGColor(gray: 1, alpha: 1)
        }
    }
}

struct CaptureStyle: Codable, Sendable, Equatable {
    var ink: CaptureInk
    var width: CGFloat = 4
    var fontSize: CGFloat = 18

    init(tool: CaptureTool) {
        ink = switch tool {
        case .highlight: .yellow
        case .text: .white
        case .redact: .black
        default: .red
        }
        if tool == .box { width = 3 }
    }
}

struct CaptureMark: Sendable {
    let tool: CaptureTool
    let start: CGPoint
    let end: CGPoint
    var points: [CGPoint] = []
    var text = ""

    var style: CaptureStyle? = nil
    private var appearance: CaptureStyle { style ?? CaptureStyle(tool: tool) }

    var color: CGColor {
        switch tool {
        case .highlight: appearance.ink.color.copy(alpha: 0.48)!
        case .blur, .crop: CGColor(gray: 1, alpha: 0.32)
        default: appearance.ink.color
        }
    }

    func path(scale: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let thickness = appearance.width * scale
        let dx = end.x - start.x, dy = end.y - start.y
        if tool == .pen {
            path.move(to: start)
            for point in points { path.addLine(to: point) }
            path.addLine(to: end)
            if points.isEmpty && start == end {
                return CGPath(ellipseIn: CGRect(x: start.x - thickness / 2, y: start.y - thickness / 2,
                                                width: thickness, height: thickness), transform: nil)
            }
            return path.copy(strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 2)
        } else if tool == .step {
            path.addEllipse(in: CGRect(x: end.x - 13 * scale, y: end.y - 13 * scale, width: 26 * scale, height: 26 * scale))
        } else if tool == .arrow {
            let length = hypot(dx, dy)
            let head = min(8 * scale + 2 * thickness, length * 0.55)
            let width = min(thickness / 2, head / 3)
            let transform = CGAffineTransform(translationX: start.x, y: start.y).rotated(by: atan2(dy, dx))
            path.addLines(between: [
                CGPoint(x: 0, y: -width), CGPoint(x: length - head, y: -width),
                CGPoint(x: length - head, y: -head / 2), CGPoint(x: length, y: 0),
                CGPoint(x: length - head, y: head / 2), CGPoint(x: length - head, y: width),
                CGPoint(x: 0, y: width)
            ], transform: transform)
            path.closeSubpath()
        } else {
            path.addRect(CGRect(origin: start, size: CGSize(width: dx, height: dy)).standardized.integral)
        }
        if tool == .box { return path.copy(strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 2) }
        return path
    }

    static func crop(_ marks: [Self], on image: CGImage) -> CGRect {
        marks.last(where: { $0.tool == .crop })?.path(scale: 1).boundingBoxOfPath
            ?? CGRect(x: 0, y: 0, width: image.width, height: image.height)
    }

    private func drawLabel(in context: CGContext, area: CGRect, scale: CGFloat) {
        guard !text.isEmpty else { return }
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, appearance.fontSize * scale, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color
        ]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) + 16 * scale
        let height = CTFontGetAscent(font) + CTFontGetDescent(font) + 10 * scale
        let fit = min(1, area.width / width, area.height / height)
        let x = max(area.minX, min(start.x, area.maxX - width * fit))
        let y = max(area.minY, min(start.y - height * fit / 2, area.maxY - height * fit))
        context.saveGState()
        context.translateBy(x: x, y: y)
        context.scaleBy(x: fit, y: fit)
        context.setFillColor(appearance.ink.contrast.copy(alpha: 0.94)!)
        context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height),
                               cornerWidth: 7 * scale, cornerHeight: 7 * scale, transform: nil))
        context.fillPath()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: 8 * scale, y: 5 * scale + CTFontGetDescent(font))
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static let processor = CIContext(options: [.cacheIntermediates: false])

    static func render(_ marks: [Self], on image: CGImage, scale: CGFloat) throws -> CGImage {
        guard !marks.isEmpty else { return image }
        let context = try CaptureImage.context(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var number = 0
        for (index, mark) in marks.enumerated() where mark.tool != .crop {
            if mark.tool == .text {
                let area = crop(Array(marks.prefix(index)), on: image)
                mark.drawLabel(in: context, area: area, scale: scale)
                continue
            }
            let path = mark.path(scale: scale)
            if mark.tool == .blur {
                let rect = path.boundingBoxOfPath
                guard let current = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
                let blurred = CIImage(cgImage: current).clampedToExtent()
                    .applyingGaussianBlur(sigma: 10 * Double(scale))
                guard let patch = processor.createCGImage(blurred, from: rect) else { throw CocoaError(.fileWriteUnknown) }
                context.draw(patch, in: rect)
                continue
            }
            context.setFillColor(mark.color)
            context.addPath(path)
            context.fillPath()
            if mark.tool == .step {
                number += 1
                let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, (number < 100 ? 14 : 11) * scale, nil)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(number), attributes: [
                    .font: font, .foregroundColor: mark.appearance.ink.contrast
                ]))
                let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                context.textPosition = CGPoint(x: mark.end.x - bounds.midX, y: mark.end.y - bounds.midY)
                CTLineDraw(line, context)
            }
        }
        let rect = crop(marks, on: image)
        let pixels = CGRect(x: rect.minX, y: CGFloat(image.height) - rect.maxY, width: rect.width, height: rect.height)
        guard let result = context.makeImage()?.cropping(to: pixels) else { throw CocoaError(.fileWriteUnknown) }
        return result
    }
}
