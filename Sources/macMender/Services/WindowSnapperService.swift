import AppKit
import ApplicationServices
import Foundation
import os

struct SnappedWindowContext: Equatable, Sendable {
    let appName: String
    let processIdentifier: pid_t
    let windowID: CGWindowID?
    let action: WindowSnapAction
    let screenVisibleFrame: CGRect
}

enum WindowSnapResult: Equatable, Sendable {
    case snapped(SnappedWindowContext)
    case restored(appName: String)
    case permissionRequired
    case noActiveWindow
    case failed(String)
}

/// Where windows were before they were snapped, so they can be put back.
///
/// A window snapped twice in a row keeps its first frame. One that was moved or resized by hand
/// since the last snap is remembered afresh from where it is now.
struct SnapFrameMemory {
    private struct Entry {
        var original: CGRect
        var snapped: CGRect?
    }

    private var entries: [String: Entry] = [:]
    private var order: [String] = []
    private let limit: Int

    init(limit: Int = 32) {
        self.limit = limit
    }

    mutating func willSnap(_ key: String, from current: CGRect) {
        if let snapped = entries[key]?.snapped, snapped.isNearlyEqual(to: current) { return }
        entries[key] = Entry(original: current)
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > limit {
            entries[order.removeFirst()] = nil
        }
    }

    /// Records the frame the window really took, which can differ from the one asked for.
    mutating func didSnap(_ key: String, to frame: CGRect) {
        entries[key]?.snapped = frame
    }

    mutating func takeOriginal(_ key: String) -> CGRect? {
        order.removeAll { $0 == key }
        return entries.removeValue(forKey: key)?.original
    }
}

private extension CGRect {
    func isNearlyEqual(to other: CGRect) -> Bool {
        abs(minX - other.minX) < 3 && abs(minY - other.minY) < 3
            && abs(width - other.width) < 3 && abs(height - other.height) < 3
    }
}

@MainActor
final class WindowSnapperService {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.ryan.macMender", category: "WindowSnapper")
    private var frameMemory = SnapFrameMemory()

    var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Converts an AppKit screen-space rect (bottom-left origin of primary display, Y up)
    /// into Accessibility/CoreGraphics global display coordinates (top-left origin of primary display, Y down).
    nonisolated static func appKitToAccessibilityRect(_ appKitRect: CGRect, primaryScreenMaxY: CGFloat) -> CGRect {
        CGRect(
            x: appKitRect.origin.x,
            y: primaryScreenMaxY - appKitRect.maxY,
            width: appKitRect.width,
            height: appKitRect.height
        )
    }

    /// Converts an Accessibility/CoreGraphics rect (top-left origin of primary display, Y down)
    /// into AppKit screen coordinates (bottom-left origin of primary display, Y up).
    nonisolated static func accessibilityToAppKitRect(_ axRect: CGRect, primaryScreenMaxY: CGFloat) -> CGRect {
        CGRect(
            x: axRect.origin.x,
            y: primaryScreenMaxY - axRect.maxY,
            width: axRect.width,
            height: axRect.height
        )
    }

    /// Snaps the focused window of the specified application (including macMender's own Settings window).
    func snap(_ action: WindowSnapAction, targetApplication: NSRunningApplication? = nil) -> WindowSnapResult {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let resolvedApp = resolveTargetApp(targetApplication)
        if resolvedApp?.processIdentifier == ownPID {
            return snapOwnWindow(action)
        }

        guard AXIsProcessTrusted() else {
            return .permissionRequired
        }

        guard let app = resolvedApp else {
            return .noActiveWindow
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let windowElement = focusedWindow(for: appElement) else {
            return .noActiveWindow
        }

        guard let primaryScreen = NSScreen.screens.first else {
            return .failed("No active display detected")
        }
        let primaryMaxY = primaryScreen.frame.maxY

        guard !WindowDiscoveryEngine.boolAttribute("AXFullScreen", from: windowElement) else {
            return .failed("Leave full screen to arrange this window.")
        }

        let currentAXRect = currentWindowRect(of: windowElement)
        let windowID = PrivateWindowAPI.windowID(of: windowElement)
        let frameKey = savedFrameKey(pid: app.processIdentifier, windowID: windowID)
        if let currentAXRect {
            frameMemory.willSnap(frameKey, from: currentAXRect)
        }

        let targetScreen = screen(forAXRect: currentAXRect, primaryScreenMaxY: primaryMaxY) ?? NSScreen.main ?? primaryScreen
        let targetAppKitRect = action.targetAppKitFrame(
            in: targetScreen.visibleFrame,
            currentWindowSize: currentAXRect?.size
        )
        let targetAXRect = Self.appKitToAccessibilityRect(targetAppKitRect, primaryScreenMaxY: primaryMaxY)

        let didApply = apply(frame: targetAXRect, to: windowElement, appElement: appElement)
        let appName = app.localizedName ?? "Active Window"
        if didApply {
            if let snappedRect = currentWindowRect(of: windowElement) {
                frameMemory.didSnap(frameKey, to: snappedRect)
            }
            logger.debug("Snapped \(appName, privacy: .private) to \(action.rawValue, privacy: .public)")
            return .snapped(SnappedWindowContext(
                appName: appName,
                processIdentifier: app.processIdentifier,
                windowID: windowID,
                action: action,
                screenVisibleFrame: targetScreen.visibleFrame
            ))
        } else {
            return .failed("Unable to resize \(appName)")
        }
    }

    /// Restores the window's pre-snap frame if saved; otherwise centers it cleanly on screen.
    func restoreOrCenter(targetApplication: NSRunningApplication? = nil) -> WindowSnapResult {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let resolvedApp = resolveTargetApp(targetApplication)
        if resolvedApp?.processIdentifier == ownPID {
            return restoreOrCenterOwnWindow()
        }

        guard AXIsProcessTrusted() else {
            return .permissionRequired
        }

        guard let app = resolvedApp else {
            return .noActiveWindow
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let windowElement = focusedWindow(for: appElement) else {
            return .noActiveWindow
        }

        let windowID = PrivateWindowAPI.windowID(of: windowElement)
        let frameKey = savedFrameKey(pid: app.processIdentifier, windowID: windowID)
        if let savedAXRect = frameMemory.takeOriginal(frameKey),
           apply(frame: savedAXRect, to: windowElement, appElement: appElement) {
            return .restored(appName: app.localizedName ?? "Active Window")
        }

        return snap(.center, targetApplication: app)
    }

    /// Snaps a specific WindowSummary (chosen in Snap Assist) into the given half on a specific screen visibleFrame.
    @discardableResult
    func snapWindow(_ window: WindowSummary, to action: WindowSnapAction, in visibleFrame: CGRect) -> Bool {
        if window.processIdentifier == ProcessInfo.processInfo.processIdentifier,
           let ownWindow = activeOwnStandardWindow(matchingWindowNumber: window.windowID) {
            let frameKey = savedFrameKey(pid: window.processIdentifier, windowID: CGWindowID(ownWindow.windowNumber))
            frameMemory.willSnap(frameKey, from: ownWindow.frame)
            let targetRect = action.targetAppKitFrame(in: visibleFrame, currentWindowSize: ownWindow.frame.size)
            ownWindow.setFrame(targetRect, display: true, animate: false)
            frameMemory.didSnap(frameKey, to: ownWindow.frame)
            return true
        }

        guard AXIsProcessTrusted(),
              let primaryScreen = NSScreen.screens.first,
              let windowElement = WindowDiscoveryEngine.resolveElement(for: window) else {
            return false
        }

        if WindowDiscoveryEngine.boolAttribute(kAXMinimizedAttribute, from: windowElement) {
            AXUIElementSetAttributeValue(windowElement, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }

        let appElement = AXUIElementCreateApplication(window.processIdentifier)
        let currentAXRect = currentWindowRect(of: windowElement)
        let frameKey = savedFrameKey(pid: window.processIdentifier, windowID: window.windowID)
        if let currentAXRect {
            frameMemory.willSnap(frameKey, from: currentAXRect)
        }

        let targetAppKitRect = action.targetAppKitFrame(in: visibleFrame, currentWindowSize: currentAXRect?.size)
        let targetAXRect = Self.appKitToAccessibilityRect(targetAppKitRect, primaryScreenMaxY: primaryScreen.frame.maxY)
        guard apply(frame: targetAXRect, to: windowElement, appElement: appElement) else { return false }
        if let snappedRect = currentWindowRect(of: windowElement) {
            frameMemory.didSnap(frameKey, to: snappedRect)
        }
        return true
    }

    private func resolveTargetApp(_ targetApplication: NSRunningApplication?) -> NSRunningApplication? {
        if let targetApplication, !targetApplication.isTerminated {
            return targetApplication
        }
        return NSWorkspace.shared.frontmostApplication
    }

    private func activeOwnStandardWindow(matchingWindowNumber windowID: CGWindowID? = nil) -> NSWindow? {
        if let windowID,
           let matched = NSApp.windows.first(where: { $0.windowNumber == Int(windowID) && $0.level == .normal && $0.styleMask.contains(.titled) }) {
            return matched
        }
        if let mainWindow = NSApp.mainWindow, mainWindow.isVisible, mainWindow.level == .normal, mainWindow.styleMask.contains(.titled) {
            return mainWindow
        }
        return NSApp.windows.first { $0.isVisible && $0.level == .normal && $0.styleMask.contains(.titled) }
    }

    private func snapOwnWindow(_ action: WindowSnapAction) -> WindowSnapResult {
        guard let window = activeOwnStandardWindow(),
              let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first else {
            return .noActiveWindow
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let windowID = CGWindowID(window.windowNumber)
        let frameKey = savedFrameKey(pid: ownPID, windowID: windowID)
        frameMemory.willSnap(frameKey, from: window.frame)
        let targetRect = action.targetAppKitFrame(in: screen.visibleFrame, currentWindowSize: window.frame.size)
        window.setFrame(targetRect, display: true, animate: false)
        frameMemory.didSnap(frameKey, to: window.frame)
        return .snapped(SnappedWindowContext(
            appName: AppIdentity.displayName,
            processIdentifier: ownPID,
            windowID: windowID,
            action: action,
            screenVisibleFrame: screen.visibleFrame
        ))
    }

    private func restoreOrCenterOwnWindow() -> WindowSnapResult {
        guard let window = activeOwnStandardWindow() else {
            return .noActiveWindow
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let frameKey = savedFrameKey(pid: ownPID, windowID: CGWindowID(window.windowNumber))
        if let savedAppKitRect = frameMemory.takeOriginal(frameKey) {
            window.setFrame(savedAppKitRect, display: true, animate: false)
            return .restored(appName: AppIdentity.displayName)
        }
        return snapOwnWindow(.center)
    }

    private func savedFrameKey(pid: pid_t, windowID: CGWindowID?) -> String {
        "\(pid):\(windowID.map(String.init) ?? "focused")"
    }

    private func focusedWindow(for appElement: AXUIElement) -> AXUIElement? {
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(appElement, attribute as CFString, &value)
            if result == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() {
                return (value as! AXUIElement)
            }
        }

        var windowsValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue) == .success,
           let windows = windowsValue as? [AXUIElement] {
            return windows.first
        }

        return nil
    }

    private func currentWindowRect(of windowElement: AXUIElement) -> CGRect? {
        let frame = WindowDiscoveryEngine.frame(of: windowElement)
        return frame.isEmpty ? nil : frame
    }

    private func screen(forAXRect axRect: CGRect?, primaryScreenMaxY: CGFloat) -> NSScreen? {
        guard let axRect else { return nil }
        let appKitRect = Self.accessibilityToAppKitRect(axRect, primaryScreenMaxY: primaryScreenMaxY)

        var bestScreen: NSScreen?
        var bestArea: CGFloat = 0
        for screen in NSScreen.screens {
            let intersection = screen.frame.intersection(appKitRect)
            if !intersection.isNull {
                let area = intersection.width * intersection.height
                if area > bestArea {
                    bestArea = area
                    bestScreen = screen
                }
            }
        }
        return bestScreen
    }

    private func apply(frame: CGRect, to windowElement: AXUIElement, appElement: AXUIElement) -> Bool {
        let enhancedUIKey = "AXEnhancedUserInterface" as CFString
        var enhancedUIValue: CFTypeRef?
        let hadEnhancedUI = AXUIElementCopyAttributeValue(appElement, enhancedUIKey, &enhancedUIValue) == .success
            && (enhancedUIValue as? Bool) == true
        if hadEnhancedUI {
            AXUIElementSetAttributeValue(appElement, enhancedUIKey, kCFBooleanFalse)
        }
        defer {
            if hadEnhancedUI {
                AXUIElementSetAttributeValue(appElement, enhancedUIKey, kCFBooleanTrue)
            }
        }

        var targetOrigin = frame.origin
        var targetSize = frame.size
        guard let posVal = AXValueCreate(.cgPoint, &targetOrigin),
              let sizeVal = AXValueCreate(.cgSize, &targetSize) else {
            return false
        }

        // Setting size, then position, then size again avoids cross-display clamping artifacts.
        let firstSize = AXUIElementSetAttributeValue(windowElement, kAXSizeAttribute as CFString, sizeVal)
        let position = AXUIElementSetAttributeValue(windowElement, kAXPositionAttribute as CFString, posVal)
        let secondSize = AXUIElementSetAttributeValue(windowElement, kAXSizeAttribute as CFString, sizeVal)

        return position == .success || firstSize == .success || secondSize == .success
    }
}
