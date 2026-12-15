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
}
