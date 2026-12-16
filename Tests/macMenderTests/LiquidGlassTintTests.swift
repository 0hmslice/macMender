import Foundation
import Testing
@testable import macMender

struct LiquidGlassTintTests {
    @Test func amountIsSavedAndKeptInRange() throws {
        var behavior = AppBehavior.default
        #expect(behavior.glassTint == nil)

        behavior.glassTint = 0.35
        let decoded = try JSONDecoder().decode(AppBehavior.self, from: JSONEncoder().encode(behavior))
        #expect(decoded.glassTint == 0.35)

        let tooHigh = try JSONDecoder().decode(AppBehavior.self, from: Data(#"{"glassTint": 4}"#.utf8))
        #expect(tooHigh.glassTint == 1)
    }

    @Test func settingsFromBeforeTheSliderMatchMacOS() throws {
        let older = try JSONDecoder().decode(AppBehavior.self, from: Data(#"{"hideDockIcon": true}"#.utf8))
        #expect(older.glassTint == nil)
    }

    @Test func sliderPositionsMapToTheSystemsRangeAndBack() {
        #expect(LiquidGlassTint.systemAmount(for: 0) == 0)
        #expect(LiquidGlassTint.systemAmount(for: 1) == 1)
        for position in stride(from: 0.0, through: 1, by: 0.05) {
            let restored = LiquidGlassTint.tint(forSystemAmount: LiquidGlassTint.systemAmount(for: position))
            #expect(abs(restored - position) < 0.0001)
        }
    }

    @Test func matchingMacOSRemovesTheAppsOwnAmount() throws {
        let name = "LiquidGlassTintTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        LiquidGlassTint.apply(1, to: defaults)
        #expect(defaults.persistentDomain(forName: name)?[LiquidGlassTint.defaultsKey] as? Double == 1)
        LiquidGlassTint.apply(nil, to: defaults)
        #expect(defaults.persistentDomain(forName: name)?[LiquidGlassTint.defaultsKey] == nil)
    }
}
