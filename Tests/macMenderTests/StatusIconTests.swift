import AppKit
import Foundation
import IOKit.ps
import Testing
@testable import macMender

struct StatusIconTests {
    private func content(_ settings: StatusIconSettings = .default, battery: BatteryStatus? = .init(
        percentage: 80, isCharging: false, isPluggedIn: false, isLowPowerMode: false
    )) -> StatusIconContent {
        StatusIconContent(wifi: .connected(bars: 3), sound: SoundStatus(volume: 0.5), battery: battery, settings: settings)
    }

    @Test func settingsSavedBeforeThisFeatureLoadWithItOff() throws {
        let behavior = try JSONDecoder().decode(AppBehavior.self, from: Data(#"{"hideDockIcon":true}"#.utf8))
        #expect(behavior.statusIcons == .default)
        #expect(!behavior.statusIcons.isEnabled)
    }

    @Test func settingsSurviveSavingAndOutOfRangeSpacingIsClamped() throws {
        var settings = StatusIconSettings.default
        settings.isEnabled = true
        settings.showsSound = false
        settings.spacing = 3
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(StatusIconSettings.self, from: data) == settings)
        #expect(try JSONDecoder().decode(StatusIconSettings.self, from: Data(#"{"spacing":99}"#.utf8)).spacing == 16)
    }

    @Test func clicksChooseTheNearestIcon() {
        let layout = StatusIconLayout(widths: [(.wifi, 20), (.sound, 20), (.battery, 25)], spacing: 10)
        #expect(layout.width == 85)
        #expect(layout.module(at: -5) == .wifi)
        #expect(layout.module(at: 24) == .wifi)
        #expect(layout.module(at: 27) == .sound)
        #expect(layout.module(at: 500) == .battery)
        #expect(StatusIconLayout(widths: [], spacing: 10).module(at: 0) == nil)
    }

    @Test func spacingChangesTheDrawnWidthByExactlyThatMuch() {
        var tight = StatusIconSettings.default
        tight.spacing = 0
        var loose = tight
        loose.spacing = 16
        let difference = StatusIconRenderer.image(for: content(loose)).size.width - StatusIconRenderer.image(for: content(tight)).size.width
        #expect(difference == 32)
    }

    @Test func changingVolumeNeverMovesTheNeighbouringIcons() {
        var quiet = content()
        quiet.sound = SoundStatus(volume: 0.1)
        #expect(StatusIconRenderer.layout(for: quiet) == StatusIconRenderer.layout(for: content()))
    }

    @Test func aMacWithoutABatteryShowsTheOtherIcons() {
        #expect(content(battery: nil).modules == [.wifi, .sound])
    }

    @Test func batteryLabelShowsTimeAndFallsBackToThePercentage() {
        var battery = BatteryStatus(percentage: 80, isCharging: false, isPluggedIn: false, minutesRemaining: 125, isLowPowerMode: false)
        #expect(battery.label(.none) == nil)
        #expect(battery.label(.percentage) == "80%")
        #expect(battery.label(.timeRemaining) == "2:05")
        battery.minutesRemaining = nil
        #expect(battery.label(.timeRemaining) == "80%")
    }

    @Test(arguments: [(-50, 3), (-65, 2), (-85, 1)])
    func wifiSignalBecomesBars(rssi: Int, bars: Int) {
        #expect(WiFiStatus(isPoweredOn: true, rssi: rssi) == .connected(bars: bars))
    }

    @Test func wifiWithoutANetworkOrPowerIsNotConnected() {
        #expect(WiFiStatus(isPoweredOn: true, rssi: 0) == .notConnected)
        #expect(WiFiStatus(isPoweredOn: false, rssi: 0) == .off)
    }

    @Test func batteryReadingHidesTimesMacOSIsStillEstimating() throws {
        let description: [String: Any] = [
            kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 41, kIOPSMaxCapacityKey: 100,
            kIOPSIsChargingKey: false, kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue, kIOPSTimeToEmptyKey: -1
        ]
        let status = try #require(BatteryReader.status(from: description, isLowPowerMode: false))
        #expect(status.percentage == 41)
        #expect(!status.isPluggedIn)
        #expect(status.timeDescription == nil)
        #expect(BatteryReader.status(from: [kIOPSTypeKey: "UPS"], isLowPowerMode: false) == nil)
    }
}

struct VolumeScrollTests {
    @Test func scrollingUpIsLouderInBothScrollDirections() {
        #expect(StatusIconController.volumeChange(scrollDelta: 10, isPrecise: false, isReversed: false) == 1.0 / 16)
        #expect(StatusIconController.volumeChange(scrollDelta: -10, isPrecise: false, isReversed: true) == 1.0 / 16)
        #expect(StatusIconController.volumeChange(scrollDelta: -40, isPrecise: true, isReversed: false) < 0)
        #expect(StatusIconController.volumeChange(scrollDelta: 0, isPrecise: false, isReversed: false) == 0)
    }
}

struct BatteryDetailsTests {
    @Test func readsHealthAndChargerFromTheSystemProfile() throws {
        let json = #"""
        {"SPPowerDataType":[
          {"sppower_battery_health_info":{"sppower_battery_cycle_count":64,"sppower_battery_health_maximum_capacity":"96%"}},
          {"sppower_ac_charger_watts":"20"}
        ]}
        """#
        let details = try #require(BatteryDetails(systemProfile: Data(json.utf8)))
        #expect(details.maximumCapacity == "96%")
        #expect(details.cycleCount == 64)
        #expect(details.adapterWatts == 20)
        #expect(BatteryDetails(systemProfile: Data("nonsense".utf8)) == nil)
    }
}

struct AppIconSpacingTests {
    @Test func oneAppsSpacingIsWrittenReadBackAndRemoved() {
        let identifier = "com.ryan.macMender.tests.spacing"
        defer { _ = AppIconSpacingService.writeSpacing(nil, for: identifier) }
        #expect(AppIconSpacingService.readSpacing(for: identifier) == nil)
        #expect(AppIconSpacingService.writeSpacing(4, for: identifier))
        #expect(AppIconSpacingService.readSpacing(for: identifier) == 4)
        #expect(AppIconSpacingService.writeSpacing(nil, for: identifier))
        #expect(AppIconSpacingService.readSpacing(for: identifier) == nil)
    }

    @Test func appleAppsAndMacMenderAreLeftAlone() {
        #expect(!AppIconSpacingService.isAdjustable("com.apple.weather.menu"))
        #expect(!AppIconSpacingService.isAdjustable(AppIdentity.bundleIdentifier))
        #expect(AppIconSpacingService.isAdjustable("org.example.app"))
    }

    @Test func sandboxIsReadFromTheAppsSignature() {
        #expect(AppIconSpacingService.isSandboxed(URL(fileURLWithPath: "/System/Applications/Calculator.app")))
        #expect(!AppIconSpacingService.isSandboxed(URL(fileURLWithPath: "/usr/bin/true")))
    }
}

@Test func hiddenWiFiSignalDoesNotMeanDisconnected() {
    for hidden in [0, -127] {
        let status = WiFiStatus(isPoweredOn: true, rssi: hidden, linked: true)
        #expect(status == .connected(bars: nil))
        #expect(status.summary == "Connected")
        #expect(WiFiStatus(isPoweredOn: false, rssi: hidden, linked: true) == .off)
        #expect(WiFiStatus(isPoweredOn: true, rssi: hidden, linked: false) == .notConnected)
    }
}
