import CoreGraphics
import Foundation
import os

struct WindowThumbnailRequest: Sendable {
    var id: WindowSummary.ID
    var windowID: CGWindowID
    /// Largest useful size in pixels; captures are scaled down to fit.
    var maxPixelSize: CGSize
}

/// Captures window contents straight from the window server, off the main thread.
/// Unlike on-screen capture this works for covered, minimized, and other-Space windows.
///
/// Captures run on their own queue, never directly in a Swift task. Each one blocks its thread
/// until the window server answers, and since macOS 27.3 that answer needs a free thread from the
/// pool Swift tasks share: capturing as many windows as there are cores left none, so every
/// capture waited out a 30-second timeout.
enum WindowThumbnailCapturer {
    private static let captureQueue = DispatchQueue(label: "macMender.windowCapture", qos: .userInitiated)

    static var isAvailable: Bool {
        PrivateWindowAPI.canCaptureWindows && CGPreflightScreenCaptureAccess()
    }

    static func capture(_ requests: [WindowThumbnailRequest]) async -> [WindowSummary.ID: CGImage] {
        guard isAvailable, !requests.isEmpty else { return [:] }
        return await withTaskGroup(of: (WindowSummary.ID, CGImage?).self) { group in
            for request in requests {
                group.addTask(priority: .userInitiated) {
                    let image = await onCaptureQueue {
                        PrivateWindowAPI.captureWindow(request.windowID)
                            .map { downscale($0, toFit: request.maxPixelSize) }
                    }
                    return (request.id, image)
                }
            }

            var images = [WindowSummary.ID: CGImage]()
            for await (id, image) in group {
                if let image {
                    images[id] = image
                }
            }
            return images
        }
    }

    /// Captures one window at the display's pixel density.
    static func captureFullResolution(_ windowID: CGWindowID) async -> CGImage? {
        await onCaptureQueue { PrivateWindowAPI.captureWindow(windowID, fullResolution: true) }
    }

    /// Work whose task is cancelled while it waits its turn is skipped.
    private static func onCaptureQueue(_ capture: @escaping @Sendable () -> CGImage?) async -> CGImage? {
        let cancellation = CaptureCancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                captureQueue.async {
                    continuation.resume(returning: cancellation.isCancelled ? nil : capture())
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    static func downscale(_ image: CGImage, toFit maxPixelSize: CGSize) -> CGImage {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard width > 0, height > 0, maxPixelSize.width > 0, maxPixelSize.height > 0 else { return image }
        let scale = min(maxPixelSize.width / width, maxPixelSize.height / height)
        guard scale < 0.9 else { return image }

        let targetWidth = max(1, Int((width * scale).rounded()))
        let targetHeight = max(1, Int((height * scale).rounded()))
        let colorSpace = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else {
            return image
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage() ?? image
    }
}

private final class CaptureCancellation: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: false)

    var isCancelled: Bool { state.withLock { $0 } }

    func cancel() {
        state.withLock { $0 = true }
    }
}
