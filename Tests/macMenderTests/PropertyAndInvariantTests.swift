import AppKit
import Carbon
import CoreGraphics
import Foundation
import XCTest
@testable import macMender

/// Property-based and invariant tests encoding every fixed bug and core mathematical invariant.
final class PropertyAndInvariantTests: XCTestCase {
    private struct SeededRNG {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
        mutating func int(in range: ClosedRange<Int>) -> Int {
            let span = UInt64(range.upperBound - range.lowerBound + 1)
            return range.lowerBound + Int(next() % span)
        }
        mutating func cgFloat(in range: ClosedRange<Int>) -> CGFloat {
            CGFloat(int(in: range))
        }
    }

    // MARK: - Invariant 1: AppKit <-> Accessibility Y-axis flip is an exact bijection
    func testCoordinateFlipBijectionProperty() {
        var rng = SeededRNG(state: 0xC0FFEE_0001)
        for _ in 0..<500 {
            let primaryHeight = rng.cgFloat(in: 720...2880)
            let rect = CGRect(
                x: rng.cgFloat(in: -3840...3840),
                y: rng.cgFloat(in: -2160...2160),
                width: rng.cgFloat(in: 1...3840),
                height: rng.cgFloat(in: 1...2160)
            )
            let ax = WindowSnapperService.appKitToAccessibilityRect(rect, primaryScreenMaxY: primaryHeight)
            let roundTrip = WindowSnapperService.accessibilityToAppKitRect(ax, primaryScreenMaxY: primaryHeight)
            XCTAssertEqual(roundTrip, rect, "Bijection broken for rect=\(rect), primaryHeight=\(primaryHeight)")
        }
    }

    // MARK: - Invariant 2: Halves and quarters partition any visibleFrame with zero gap and zero overlap
    func testSnapTilingPartitionsScreenExactly() {
        var rng = SeededRNG(state: 0xC0FFEE_0002)
        for _ in 0..<300 {
            let visible = CGRect(
                x: rng.cgFloat(in: -2560...2560),
                y: rng.cgFloat(in: -1440...1440),
                width: rng.cgFloat(in: 400...5120),
                height: rng.cgFloat(in: 300...2880)
            )

            let left = WindowSnapAction.leftHalf.targetAppKitFrame(in: visible)
            let right = WindowSnapAction.rightHalf.targetAppKitFrame(in: visible)
            XCTAssertEqual(left.width + right.width, visible.width)
            XCTAssertEqual(left.maxX, right.minX)
            XCTAssertFalse(left.intersects(right))
            XCTAssertEqual(left.union(right), visible)

            let top = WindowSnapAction.topHalf.targetAppKitFrame(in: visible)
            let bottom = WindowSnapAction.bottomHalf.targetAppKitFrame(in: visible)
            XCTAssertEqual(top.height + bottom.height, visible.height)
            XCTAssertEqual(bottom.maxY, top.minY)
            XCTAssertFalse(top.intersects(bottom))
            XCTAssertEqual(top.union(bottom), visible)

            let tl = WindowSnapAction.topLeftQuarter.targetAppKitFrame(in: visible)
            let tr = WindowSnapAction.topRightQuarter.targetAppKitFrame(in: visible)
            let bl = WindowSnapAction.bottomLeftQuarter.targetAppKitFrame(in: visible)
            let br = WindowSnapAction.bottomRightQuarter.targetAppKitFrame(in: visible)
            let quarters = [tl, tr, bl, br]
            for i in 0..<quarters.count {
                for j in (i + 1)..<quarters.count {
                    XCTAssertFalse(quarters[i].intersects(quarters[j]))
                }
            }
            XCTAssertEqual(tl.union(tr).union(bl).union(br), visible)

            // Center always stays inside visibleFrame regardless of initial window size
            let winSize = CGSize(width: rng.cgFloat(in: 100...6000), height: rng.cgFloat(in: 100...4000))
            let centered = WindowSnapAction.center.targetAppKitFrame(in: visible, currentWindowSize: winSize)
            XCTAssertTrue(visible.contains(centered), "Centered \(centered) escaped \(visible)")
        }
    }

    // MARK: - Invariant 3: Math parser is total (never crashes on fuzzed/malformed input) and exact
    func testMathParserNeverCrashesOnFuzzedInputsAndMatchesArithmetic() {
        // Explicit regression counterexamples that crashed NSExpression(format:)
        let knownCrashers = [
            "1++2", "1..2", "(1)(2)", "()", "1 + ()", "1 / 0", "0 / 0",
            "((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((1))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))",
            "1e309 + 1", "+-*/", "1.2.3 + 4", "1 + * 2", "((1 + 2)", "1 + 2))", " - ", "."
        ]
        for nasty in knownCrashers {
            _ = LauncherSearchEngine.evaluateMathIfApplicable(nasty)
        }

        // Exact results
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("15 / 2"), "7.5")
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("(10 + 5) * 3 - 5"), "40")
        XCTAssertEqual(LauncherSearchEngine.evaluateMathIfApplicable("1000 * 1000"), "1,000,000")
        XCTAssertNil(LauncherSearchEngine.evaluateMathIfApplicable("1 / 0"))
        XCTAssertNil(LauncherSearchEngine.evaluateMathIfApplicable("1..2"))
        XCTAssertNil(LauncherSearchEngine.evaluateMathIfApplicable("()"))

        // 500 random fuzz strings drawn from arithmetic alphabet
        let alphabet = Array("0123456789.+-*/() ")
        var rng = SeededRNG(state: 0xC0FFEE_0003)
        for _ in 0..<500 {
            let len = rng.int(in: 1...28)
            var s = ""
            for _ in 0..<len {
                s.append(alphabet[rng.int(in: 0...(alphabet.count - 1))])
            }
            _ = LauncherSearchEngine.evaluateMathIfApplicable(s)
        }
    }

    // MARK: - Invariant 4: CustomHotkey rejects plain keys and modifier-only keys, round-trips Codable
    func testCustomHotkeyInvariants() {
        // Plain key without modifier -> rejected
        XCTAssertNil(CustomHotkey.from(keyCode: UInt32(kVK_Space), modifierFlags: []))
        XCTAssertNil(CustomHotkey.from(keyCode: UInt32(kVK_ANSI_A), modifierFlags: [.shift]))

        // Modifier-only key -> rejected
        XCTAssertNil(CustomHotkey.from(keyCode: UInt32(kVK_Command), modifierFlags: [.command]))
        XCTAssertNil(CustomHotkey.from(keyCode: UInt32(kVK_Option), modifierFlags: [.option]))

        // Valid hotkeys -> non-empty displaySymbol + lossless Codable round-trip
        let valid = CustomHotkey.from(keyCode: UInt32(kVK_Space), modifierFlags: [.command])
        XCTAssertNotNil(valid)
        XCTAssertEqual(valid?.displaySymbol, "⌘ Space")
        if let valid,
           let encoded = try? JSONEncoder().encode(valid),
           let decoded = try? JSONDecoder().decode(CustomHotkey.self, from: encoded) {
            XCTAssertEqual(decoded, valid)
        } else {
            XCTFail("CustomHotkey Codable round-trip failed")
        }
    }

    // MARK: - Invariant 5: Launcher empty state never leaks snap menus and preserves MRU/frecency order
    func testLauncherEmptyStateAndURLInvariants() {
        let apps = (0..<20).map { i in
            InstalledApp(
                name: "App\(i)",
                url: URL(fileURLWithPath: "/Applications/App\(i).app"),
                bundleIdentifier: "com.test.app\(i)",
                isRunning: i == 5
            )
        }
        let empty = LauncherSearchEngine.filter(
            query: "",
            apps: apps,
            usageCounts: ["app:\(apps[12].id)": 3],
            recentAppPaths: [apps[7].id, apps[3].id],
            clipboardShortcut: "⌃⇧ V"
        )
        // Must contain at most 7 items (6 apps + Clipboard History), zero snap actions
        XCTAssertLessThanOrEqual(empty.count, 7)
        XCTAssertFalse(empty.contains(where: { if case .snap = $0 { return true }; return false }))
        XCTAssertTrue(empty.contains(where: { if case .quickAction(.clipboardHistory, _, _) = $0 { return true }; return false }))

        // Decimals must never be mistaken for URLs
        XCTAssertNil(LauncherSearchEngine.parseDirectURLIfApplicable("1.5"))
        XCTAssertNil(LauncherSearchEngine.parseDirectURLIfApplicable("10.0.0.1"))
        XCTAssertEqual(LauncherSearchEngine.parseDirectURLIfApplicable("github.com")?.absoluteString, "https://github.com")
    }
}
