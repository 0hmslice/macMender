import Foundation
import IOKit

/// Read-only AppleSMC client. The controller's 80-byte request has the key at 0,
/// metadata at 28, result at 40, operation at 42 and the payload at 48.
final class HardwareSensors {
    private var connection: io_connect_t = 0
    private var formats: [String: (UInt32, UInt32)] = [:]
    private var missing = Set<String>()

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(connection) }

    private func read(_ key: String, length: UInt32?) -> Data? {
        guard key.utf8.count == 4 else { return nil }
        var input = Data(count: 80)
        input.replaceSubrange(0..<4, with: key.utf8.reversed())
        input[42] = length == nil ? 9 : 5
        if let length { input[28] = UInt8(length) }
        var output = Data(count: 80)
        var size = 80
        let result = input.withUnsafeBytes { source in
            output.withUnsafeMutableBytes { buffer in
                IOConnectCallStructMethod(connection, 2, source.baseAddress, 80, buffer.baseAddress, &size)
            }
        }
        guard result == KERN_SUCCESS, size == 80, output[40] == 0 else { return nil }
        return output
    }

    func value(_ key: String) -> Double? {
        guard !missing.contains(key) else { return nil }
        if formats[key] == nil {
            guard let info = read(key, length: nil) else { missing.insert(key); return nil }
            formats[key] = info.withUnsafeBytes {
                ($0.loadUnaligned(fromByteOffset: 28, as: UInt32.self), $0.loadUnaligned(fromByteOffset: 32, as: UInt32.self))
            }
        }
        guard let (size, type) = formats[key], (1...32).contains(size), let data = read(key, length: size) else { return nil }
        let n: Double
        switch type {
        case 0x666c7420: n = Double(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 48, as: Float.self) })
        case 0x73703738: n = Double(Int8(bitPattern: data[48])) + Double(data[49]) / 256
        case 0x66706532: n = Double(Int(data[48]) * 256 + Int(data[49])) / 4
        case 0x75693820: n = Double(data[48])
        default: return nil
        }
        return n.isFinite ? n : nil
    }

    func temperatures(_ keys: [String]) -> [Double] {
        keys.compactMap(value).filter { $0 > 0 && $0 < 130 }
    }

    func snapshot() -> [String: Double] {
        var readings = [String: Double]()
        let groups = [
            ("CPU", ["TC0P", "TC0D", "TC0E", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0b", "Tp0f", "Tp0j", "Tp0n", "Tp0r", "Tp1h", "Tp1t"]),
            ("GPU", ["TG0P", "TG0D", "Tg0e", "Tg0f", "Tg0m", "Tg0n", "Tg0q", "Tg0r", "Tg05", "Tg0L"]),
            ("Battery", ["TB0T", "TB1T", "TB2T"]), ("SSD", ["TH0T", "TH0P"])
        ]
        for (name, keys) in groups {
            let values = temperatures(keys)
            if !values.isEmpty { readings[name] = values.reduce(0, +) / Double(values.count) }
        }
        for i in 0..<min(8, max(0, Int(value("FNum") ?? 0))) {
            if let rpm = value("F\(i)Ac"), (0...30000).contains(rpm) { readings["Fan \(i + 1)"] = rpm }
        }
        readings["System"] = value("PSTR")
        readings["Input"] = value("PDTR")
        readings["Voltage"] = value("VD0R")
        return readings
    }
}
