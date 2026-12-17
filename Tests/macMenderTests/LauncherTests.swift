import AppKit
import CryptoKit
import CoreGraphics
import Foundation
import XCTest
@testable import macMender

final class LauncherTests: XCTestCase {
    func testAppKitToAccessibilityYAxisFlipPrimaryDisplay() {
        // Primary display 1440x900, 25pt menu bar -> visibleFrame = (0, 0, 1440, 875)
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let primaryMaxY: CGFloat = 900

        let leftAppKit = WindowSnapAction.leftHalf.targetAppKitFrame(in: visible)
        let leftAX = WindowSnapperService.appKitToAccessibilityRect(leftAppKit, primaryScreenMaxY: primaryMaxY)
        XCTAssertEqual(leftAX, CGRect(x: 0, y: 25, width: 720, height: 875))

        let topHalfAppKit = WindowSnapAction.topHalf.targetAppKitFrame(in: visible)
        let topHalfAX = WindowSnapperService.appKitToAccessibilityRect(topHalfAppKit, primaryScreenMaxY: primaryMaxY)
        XCTAssertEqual(topHalfAX, CGRect(x: 0, y: 25, width: 1440, height: 438))

        let bottomHalfAppKit = WindowSnapAction.bottomHalf.targetAppKitFrame(in: visible)
        let bottomHalfAX = WindowSnapperService.appKitToAccessibilityRect(bottomHalfAppKit, primaryScreenMaxY: primaryMaxY)
        XCTAssertEqual(bottomHalfAX, CGRect(x: 0, y: 463, width: 1440, height: 437))
    }

    func testQuarterAndSecondaryDisplayCoordinateConversion() {
        // Secondary display positioned above primary (primary height = 900)
        let secondaryVisible = CGRect(x: 0, y: 900, width: 1920, height: 1055)
        let primaryMaxY: CGFloat = 900

        let topRightAppKit = WindowSnapAction.topRightQuarter.targetAppKitFrame(in: secondaryVisible)
        let topRightAX = WindowSnapperService.appKitToAccessibilityRect(topRightAppKit, primaryScreenMaxY: primaryMaxY)
        XCTAssertEqual(topRightAX.origin.x, 960)
        XCTAssertEqual(topRightAX.origin.y, -1055)
        XCTAssertEqual(topRightAX.width, 960)
        XCTAssertEqual(topRightAX.height, 528)

        let roundTrip = WindowSnapperService.accessibilityToAppKitRect(topRightAX, primaryScreenMaxY: primaryMaxY)
        XCTAssertEqual(roundTrip, topRightAppKit)
    }

    func testCenterPreservesWindowSizeWhenSmallerThanScreen() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let centered = WindowSnapAction.center.targetAppKitFrame(
            in: visible,
            currentWindowSize: CGSize(width: 800, height: 600)
        )
        XCTAssertEqual(centered, CGRect(x: 320, y: 150, width: 800, height: 600))
    }

    func testSearchEngineFindsSnapActionsAndApps() {
        let apps = [
            InstalledApp(name: "Safari", url: URL(fileURLWithPath: "/System/Applications/Safari.app"), bundleIdentifier: "com.apple.Safari"),
            InstalledApp(name: "Slack", url: URL(fileURLWithPath: "/Applications/Slack.app"), bundleIdentifier: "com.tinyspeck.slackmacgap")
        ]

        let snapResults = LauncherSearchEngine.filter(query: "left half", apps: apps)
        XCTAssertEqual(snapResults.first, .snap(.leftHalf))

        let appResults = LauncherSearchEngine.filter(query: "saf", apps: apps)
        XCTAssertEqual(appResults.first, .app(apps[0]))

        let emptyResults = LauncherSearchEngine.filter(
            query: "",
            apps: apps,
            recentAppPaths: [apps[1].id],
            clipboardShortcut: "⌃⇧ V"
        )
        XCTAssertEqual(emptyResults.first, .app(apps[1]))
        XCTAssertFalse(emptyResults.contains(where: { if case .snap = $0 { return true }; return false }))
        XCTAssertTrue(emptyResults.contains(where: { if case .quickAction(.clipboardHistory, _, _) = $0 { return true }; return false }))
    }

    func testSmallResultsAreNotRoundedToZero() {
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("1/10000000"), "1e-07")
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("0.1+0.2"), "0.3")
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("5-5"), "0")
    }

    func testDatesAndPhoneNumbersAreNotSums() {
        XCTAssertNil(LauncherSearchEngine.evaluateMathIfApplicable("2026-12-15"))
        XCTAssertNil(LauncherSearchEngine.evaluateMathIfApplicable("416-555-0199"))
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("10-3-2"), "5")
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("2026 - 12 - 15"), "1,999")
    }

    func testFileNamesAreNotWebAddresses() {
        XCTAssertNil(LauncherSearchEngine.parseDirectURLIfApplicable("report.pdf"))
        XCTAssertNil(LauncherSearchEngine.parseDirectURLIfApplicable("node.js"))
        XCTAssertEqual(LauncherSearchEngine.parseDirectURLIfApplicable("github.com/a?b=c")?.host, "github.com")
    }

    func testWebSearchKeepsSymbols() {
        XCTAssertEqual(
            LauncherSearchEngine.webSearchURL(for: "AT&T C++ #1")?.absoluteString,
            "https://www.google.com/search?q=AT%26T%20C%2B%2B%20%231"
        )
    }

    func testSnapMemoryRestoresTheFrameBeforeTheFirstSnap() {
        let start = CGRect(x: 100, y: 100, width: 600, height: 400)
        let left = CGRect(x: 0, y: 25, width: 720, height: 875)
        let right = left.offsetBy(dx: 720, dy: 0)
        var memory = SnapFrameMemory()
        memory.willSnap("a", from: start)
        memory.didSnap("a", to: left)
        memory.willSnap("a", from: left)
        memory.didSnap("a", to: right)
        XCTAssertEqual(memory.takeOriginal("a"), start)
        XCTAssertNil(memory.takeOriginal("a"))
    }

    func testSnapMemoryForgetsTheOldFrameOnceAWindowIsMovedByHand() {
        let left = CGRect(x: 0, y: 25, width: 720, height: 875)
        let moved = CGRect(x: 300, y: 200, width: 500, height: 500)
        var memory = SnapFrameMemory()
        memory.willSnap("a", from: CGRect(x: 100, y: 100, width: 600, height: 400))
        memory.didSnap("a", to: left)
        memory.willSnap("a", from: moved)
        XCTAssertEqual(memory.takeOriginal("a"), moved)
    }

    func testClipboardHistoryFileIsPrivateAndRemovedWhenEmpty() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(url: directory.appendingPathComponent("clipboard-history.json"), testKey: SymmetricKey(size: .bits256))
        let entry = ClipboardEntry(id: UUID(), content: "sample", copiedAt: Date(timeIntervalSince1970: 0), isPinned: false, sourceAppName: nil)
        try store.save([entry])
        try store.save([entry])
        let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual(try store.load(), [entry])
        try store.save([])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url.path))
    }

    /// More captures than there are cores used to leave Swift's shared threads blocked for
    /// 30 seconds on macOS 27.3. Without permission, or for windows that do not exist, each
    /// request still has to come back promptly.
    func testManyCapturesAtOnceComeBackPromptly() async {
        let requests = (0..<40).map {
            WindowThumbnailRequest(id: "missing-\($0)", windowID: CGWindowID.max - UInt32($0), maxPixelSize: CGSize(width: 100, height: 100))
        }
        let start = Date()
        _ = await WindowThumbnailCapturer.capture(requests)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testMacCanLockItsScreen() {
        XCTAssertTrue(PrivateWindowAPI.canLockScreen)
    }
}

extension LauncherTests {
    @MainActor
    func testLauncherSearchFieldRegistersBeforeFirstPresentation() {
        _ = NSApplication.shared
        let panel = LauncherPanel(contentRect: CGRect(x: 0, y: 0, width: 320, height: 60),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let field = PanelSearchField(frame: CGRect(x: 0, y: 0, width: 260, height: 24))
        panel.contentView?.addSubview(field)
        XCTAssertTrue(panel.initialFirstResponder === field)
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        field.stringValue = "typed"
        panel.focusSearch()
        XCTAssertEqual(field.stringValue, "typed")
        XCTAssertFalse(panel.isVisible)
    }
}
