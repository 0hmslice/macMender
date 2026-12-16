import AppKit

/// The app icon's "M" — a thread that ends in the eye of a needle — redrawn for the menu bar, where
/// straight edges have to land on whole pixels to stay sharp.
enum MacMenderStatusIcon {
    static let size = NSSize(width: 22, height: 18)

    private static let needleX: CGFloat = 17

    static func makeImage() -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.set()
            thread.stroke()
            erase { needle(halfWidth: 2.4).fill() }
            needle(halfWidth: 1.5).fill()
            erase { eye.fill() }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "macMender"
        return image
    }

    private static func erase(_ draw: () -> Void) {
        let context = NSGraphicsContext.current
        context?.compositingOperation = .clear
        draw()
        context?.compositingOperation = .sourceOver
    }

    private static var thread: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 3.75, y: 1.75))
        path.line(to: NSPoint(x: 3.75, y: 12.6))
        path.curve(
            to: NSPoint(x: 7.8, y: 13.1),
            controlPoint1: NSPoint(x: 3.75, y: 16.4), controlPoint2: NSPoint(x: 6.9, y: 16.7)
        )
        path.curve(
            to: NSPoint(x: 9.1, y: 8),
            controlPoint1: NSPoint(x: 8.4, y: 10.9), controlPoint2: NSPoint(x: 8.6, y: 9.5)
        )
        path.curve(
            to: NSPoint(x: 12.2, y: 8),
            controlPoint1: NSPoint(x: 9.7, y: 6.2), controlPoint2: NSPoint(x: 11.5, y: 6.2)
        )
        path.curve(
            to: NSPoint(x: needleX, y: 13),
            controlPoint1: NSPoint(x: 13, y: 10.2), controlPoint2: NSPoint(x: 14.2, y: 13)
        )
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        return path
    }

    private static func needle(halfWidth: CGFloat) -> NSBezierPath {
        let x = needleX
        let path = NSBezierPath()
        path.move(to: NSPoint(x: x, y: 17))
        path.curve(
            to: NSPoint(x: x + halfWidth, y: 14.5),
            controlPoint1: NSPoint(x: x + halfWidth * 0.85, y: 17), controlPoint2: NSPoint(x: x + halfWidth, y: 16)
        )
        path.curve(
            to: NSPoint(x: x, y: 1),
            controlPoint1: NSPoint(x: x + halfWidth, y: 9), controlPoint2: NSPoint(x: x + halfWidth * 0.35, y: 2)
        )
        path.curve(
            to: NSPoint(x: x - halfWidth, y: 14.5),
            controlPoint1: NSPoint(x: x - halfWidth * 0.35, y: 2), controlPoint2: NSPoint(x: x - halfWidth, y: 9)
        )
        path.curve(
            to: NSPoint(x: x, y: 17),
            controlPoint1: NSPoint(x: x - halfWidth, y: 16), controlPoint2: NSPoint(x: x - halfWidth * 0.85, y: 17)
        )
        path.close()
        return path
    }

    private static var eye: NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: needleX - 0.5, y: 12, width: 1, height: 3.5), xRadius: 0.5, yRadius: 0.5)
    }
}
