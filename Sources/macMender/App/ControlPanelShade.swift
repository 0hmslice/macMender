import AppKit

/// Softly blurs and dims the screen around the panel, as macOS does behind Control Center, so the
/// clear glass stays readable over a page of text. It is a window of its own so that clicks pass
/// through it.
final class ControlPanelShade: NSPanel {
    private static let opacity: Float = 0.105
    private static let blurRadius = 4.0
    /// How far the shade reaches past the controls at full strength, and how gradually it ends.
    private static let reach: CGFloat = 40
    private static let falloff: CGFloat = 45

    private let dimming = CALayer()
    private let blurMask = CALayer()

    /// - Parameter panelFrame: Where the panel's window is, with room for its tallest contents.
    init(around panelFrame: NSRect) {
        let margin = Self.reach + Self.falloff * 2
        let frame = panelFrame.insetBy(dx: -margin, dy: -margin)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        animationBehavior = .none

        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        for layer in [dimming, blurMask] {
            layer.frame = view.bounds
            layer.shadowRadius = Self.falloff
            layer.shadowOffset = .zero
        }
        dimming.shadowOpacity = Self.opacity
        blurMask.shadowOpacity = 1
        if let blur = Self.makeBlur() {
            blur.frame = view.bounds
            blur.mask = blurMask
            view.layer?.addSublayer(blur)
        }
        view.layer?.addSublayer(dimming)
        contentView = view
    }

    /// Part of it is meant to fall outside the screen.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Follows the controls as they open, close, and change.
    func cover(height: CGFloat, below inset: CGFloat) {
        let bounds = dimming.bounds.insetBy(dx: Self.falloff * 2 + inset, dy: Self.falloff * 2)
        let height = height + Self.reach * 2
        let path = CGPath(
            roundedRect: CGRect(x: bounds.minX, y: bounds.maxY - inset - height, width: bounds.width, height: height),
            cornerWidth: Self.reach, cornerHeight: Self.reach, transform: nil
        )
        for layer in [dimming, blurMask] {
            if let old = layer.shadowPath {
                let animation = CABasicAnimation(keyPath: "shadowPath")
                animation.fromValue = old
                animation.duration = 0.3
                layer.add(animation, forKey: "shadowPath")
            }
            layer.shadowPath = path
        }
    }

    /// A layer that blurs the windows behind it and nothing more. `NSVisualEffectView` would also
    /// add a colour of its own. `nil` if macOS no longer has it, which leaves only the dimming.
    private static func makeBlur() -> CALayer? {
        let makeFilter = NSSelectorFromString("filterWithType:")
        guard let backdropType = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              backdropType.instancesRespond(to: NSSelectorFromString("setWindowServerAware:")),
              let filterType = NSClassFromString("CAFilter") as? NSObject.Type, filterType.responds(to: makeFilter),
              let filter = filterType.perform(makeFilter, with: "gaussianBlur")?.takeUnretainedValue() as? NSObject
        else { return nil }
        filter.setValue(blurRadius, forKey: "inputRadius")
        filter.setValue(true, forKey: "inputNormalizeEdges")
        let layer = backdropType.init()
        layer.setValue(true, forKey: "windowServerAware")
        layer.filters = [filter]
        return layer
    }
}
