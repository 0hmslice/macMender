import SwiftUI

/// Downsample the original artwork before SwiftUI composites the animated stage.
/// A 128-point icon needs 128 pixels on an external 1× display and 256 on Retina.
struct TourAppIcon: View {
    let side: CGFloat
    @Environment(\.displayScale) private var displayScale
    private static let cache = NSCache<NSNumber, CGImage>()

    var body: some View {
        Group {
            if let bitmap = Self.bitmap(pixels: Int((side * displayScale).rounded())) {
                Image(decorative: bitmap, scale: displayScale)
            } else {
                Image(nsImage: MacMenderBrandAssets.applicationIconImage).resizable()
            }
        }
        .frame(width: side, height: side)
    }

    static func bitmap(pixels: Int) -> CGImage? {
        let key = NSNumber(value: pixels)
        if let cached = cache.object(forKey: key) { return cached }
        guard let source = MacMenderBrandAssets.applicationIconImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        guard let result = context.makeImage() else { return nil }
        cache.setObject(result, forKey: key)
        return result
    }
}
