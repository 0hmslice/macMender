import Foundation
import IOKit.ps

/// Reads the internal battery, and reports every change macOS announces.
@MainActor
final class BatteryReader {
    var onChange: (() -> Void)?
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let reader = Unmanaged<BatteryReader>.fromOpaque(context).takeUnretainedValue()
            // The source is added to the main run loop below, so this is always the main thread.
            MainActor.assumeIsolated { reader.onChange?() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    func stop() {
        guard let source else { return }
        CFRunLoopSourceInvalidate(source)
        self.source = nil
    }

    /// `nil` on a Mac without a battery.
    func read() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        return sources
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .lazy
            .compactMap { Self.status(from: $0, isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled) }
            .first
    }

    /// Takes a moment, so it is read only while the battery's details are open.
    nonisolated static func readDetails() async -> BatteryDetails? {
        SystemProfiler.read("SPPowerDataType").flatMap(BatteryDetails.init(systemProfile:))
    }

    nonisolated static func status(from description: [String: Any], isLowPowerMode: Bool) -> BatteryStatus? {
        guard description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = description[kIOPSCurrentCapacityKey] as? Int,
              let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { return nil }
        let isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
        let minutes = description[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
        return BatteryStatus(
            percentage: min(100, max(0, Int((Double(current) / Double(maximum) * 100).rounded()))),
            isCharging: isCharging,
            isPluggedIn: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
            // macOS uses -1 while it is still estimating.
            minutesRemaining: minutes.flatMap { $0 > 0 ? $0 : nil },
            isLowPowerMode: isLowPowerMode
        )
    }
}
