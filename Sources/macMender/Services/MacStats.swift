import AppKit
import IOKit

enum MoleCLI {
    static var executable: URL? {
        ["/opt/homebrew/bin/mo", "/usr/local/bin/mo", NSHomeDirectory() + "/.local/bin/mo"]
            .first(where: FileManager.default.isExecutableFile).map { URL(fileURLWithPath: $0) }
    }

    static func command(_ url: URL, _ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = url
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin", "NO_COLOR": "1"]
        ) { _, new in new }
        return process
    }
}

enum Reading: String, CaseIterable, Codable, Identifiable {
    case power = "Power", cpu = "CPU", gpu = "GPU", memory = "RAM", disk = "Disk", network = "Network"
    case storage = "Storage", battery = "Battery", temperature = "Temperature", fans = "Fans"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .power: "bolt.fill"
        case .cpu: "cpu"
        case .gpu: "display"
        case .memory: "memorychip"
        case .disk: "externaldrive.fill"
        case .network: "arrow.up.arrow.down"
        case .storage: "internaldrive.fill"
        case .battery: "battery.75percent"
        case .temperature: "thermometer.medium"
        case .fans: "fan.fill"
        }
    }

    var width: CGFloat {
        switch self {
        case .network, .disk: 64
        case .fans, .temperature, .storage, .battery: 52
        default: 38
        }
    }
}

struct StatsLayout: Codable, Equatable {
    var order = Reading.allCases
    var strip = Set(Reading.allCases.prefix(6))
    var panel = Set(Reading.allCases)
    var enabled = false
    var interval = 3
    var processes = true
    var accessories = true
    var useMole: Bool?
    var alerts: [String: Double]?
    var zones: [String]?
    var widgets: [String: StatsWidget]?
    var colours: [String: StatsColour]?
    var networkBits: Bool?
    var groupProcesses: Bool?
    var sensor: String?
    var latencyHost: String?
    var historyCount: Int?
    var processCount: Int?
    var selectedInterface: String?
    var selectedVolume: String?
    var fahrenheit: Bool?
    var activeAlerts: Bool { !(alerts ?? [:]).isEmpty }
}

struct MacSample: Decodable, Sendable {
    struct CPU: Decodable { let usage: Double; let per_core: [Double]?; let load1: Double? }
    struct GPU: Decodable { let name: String; let usage: Double? }
    struct Memory: Decodable { let used_percent, used, total, swap_used: Double; let pressure: String? }
    struct Drive: Decodable { let mount: String; let used_percent, used, total: Double }
    struct IO: Decodable { let read_rate, write_rate: Double }
    struct Interface: Decodable { let rx_rate_mbs, tx_rate_mbs: Double; var name: String? }
    struct Battery: Decodable { let percent: Double; let status, health: String?; let cycle_count: Int?; var time_left: String?; var capacity: Double? }
    struct Sensors: Decodable { let system_power, cpu_temp, gpu_temp, battery_temp, fan_speed: Double? }
    struct Job: Decodable { let name: String; let cpu, memory_bytes: Double }
    struct Accessory: Decodable { let name, battery: String; let connected: Bool }
    let cpu: CPU
    let memory: Memory
    let gpu: [GPU]?
    let disks: [Drive]?
    let disk_io: IO?
    let network: [Interface]?
    let batteries: [Battery]?
    let thermal: Sensors?
    let bluetooth: [Accessory]?
    let top_processes: [Job]?
    let uptime: String?
    var deviceUsage: Double?
    var sensors: [String: Double]?
    var selectedSensor: String?
    var interfaceFilter: String?
    var volumeFilter: String?
    var fahrenheit: Bool?
    var networkTotals: [String: [Double]]?
    var gpuDetails: [String: Double]?
    var memoryDetails: [String: Double]?
    var links: [Interface]? {
        guard let interfaceFilter else { return network }
        let matching = network?.filter { $0.name == interfaceFilter }
        return matching?.isEmpty == true ? nil : matching
    }
    func degrees(_ n: Double) -> String {
        fahrenheit == true ? String(format: "%.0f°F", n * 1.8 + 32) : String(format: "%.0f°C", n)
    }

    static func gpuUtilization() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?
            .takeRetainedValue() as? [String: Any]
        return stats?["Device Utilization %"] as? Double
    }

    var drive: Drive? {
        if let volumeFilter { return disks?.first { $0.mount == volumeFilter } }
        return disks?.first { $0.mount == "/" } ?? disks?.first
    }
    var temperature: (String, Double)? {
        if let selectedSensor { return sensors?[selectedSensor].map { (selectedSensor, $0) } }
        for (name, value) in [("CPU", thermal?.cpu_temp), ("GPU", thermal?.gpu_temp), ("Battery", thermal?.battery_temp)] {
            if let value, value > 0 { return (name, value) }
        }
        return nil
    }

    func value(_ reading: Reading) -> Double? {
        switch reading {
        case .power: thermal?.system_power.flatMap { $0 > 0 ? $0 : nil }
        case .cpu: cpu.usage
        case .gpu: deviceUsage ?? gpu?.first?.usage.flatMap { $0 >= 0 ? $0 : nil }
        case .memory: memory.used_percent
        case .disk: disk_io.map { $0.read_rate + $0.write_rate }
        case .network: links?.reduce(0) { $0 + $1.rx_rate_mbs + $1.tx_rate_mbs }
        case .storage: drive?.used_percent
        case .battery: batteries?.first?.percent
        case .temperature: temperature?.1
        case .fans: thermal?.fan_speed.flatMap { $0 > 0 || sensors?.keys.contains("Fan 1") == true ? $0 : nil }
        }
    }

    static func rate(_ speed: Double) -> String {
        let (n, unit) = speed >= 1024 ? (speed / 1024, "G") : speed >= 1 ? (speed, "M") : (speed * 1024, "K")
        return String(format: n < 10 && n > 0 ? "%.1f" : "%.0f", n) + unit
    }

    func lines(_ reading: Reading) -> [String] {
        guard let n = value(reading) else { return [reading.rawValue, "—"] }
        switch reading {
        case .disk:
            return ["R " + Self.rate(disk_io?.read_rate ?? 0), "W " + Self.rate(disk_io?.write_rate ?? 0)]
        case .network:
            let down = links?.reduce(0) { $0 + $1.rx_rate_mbs } ?? 0
            return ["↑ " + Self.rate(n - down), "↓ " + Self.rate(down)]
        case .power: return ["Power", String(format: "%.0f W", n)]
        case .temperature: return [temperature?.0 ?? "Temp", degrees(n)]
        case .fans: return ["RPM", String(format: "%.0f", n)]
        default: return [reading.rawValue, String(format: "%.0f%%", n)]
        }
    }

    func summary(_ reading: Reading) -> String {
        let parts = lines(reading)
        if reading == .network || reading == .disk, value(reading) != nil {
            return parts.joined(separator: "   ") + "B/s"
        }
        if reading == .fans, value(reading) != nil { return parts[1] + " rpm" }
        if reading == .temperature, value(reading) != nil { return parts.joined(separator: " ") }
        return parts[1]
    }
}

@MainActor
final class MacStats: ObservableObject {
    @Published var layout: StatsLayout {
        didSet {
            defaults.set(try? JSONEncoder().encode(layout), forKey: "stats.layout")
            if oldValue.selectedInterface != layout.selectedInterface { history[.network] = [] }
            if oldValue.selectedVolume != layout.selectedVolume { history[.storage] = [] }
            if oldValue.sensor != layout.sensor { history[.temperature] = [] }
            if oldValue.alerts != layout.alerts { gate = StatsAlertGate() }
            reconcile()
        }
    }
    @Published private(set) var sample: MacSample?
    @Published private(set) var history: [Reading: [Double]] = [:]
    @Published private(set) var message: String?
    @Published private(set) var paused = false
    @Published var alertError: String?
    var gate = StatsAlertGate()
    private var observers = Set<UUID>()
    private let defaults: UserDefaults
    private var process: Process?
    private var interval = 0
    private var polling: Task<Void, Never>?
    private var generation = UUID()
    private var details: (Bool, Bool) {
        (!observers.isEmpty && layout.processes, !observers.isEmpty && layout.accessories)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        layout = defaults.data(forKey: "stats.layout").flatMap { try? JSONDecoder().decode(StatsLayout.self, from: $0) } ?? StatsLayout()
    }

    func observe(_ id: UUID, visible: Bool) {
        if visible { observers.insert(id) } else { observers.remove(id) }
        reconcile()
    }

    func setPaused(_ value: Bool) {
        paused = value
        reconcile()
    }

    func reconcile() {
        let needed = !paused && ((layout.enabled && !layout.strip.isEmpty) || layout.activeAlerts || !observers.isEmpty)
        let useMole = layout.useMole == true
        if needed, interval == layout.interval, useMole ? process != nil : polling != nil { return }
        gate = StatsAlertGate()
        generation = UUID()
        polling?.cancel()
        polling = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        sample = nil
        history = [:]
        message = nil
        guard needed else { return }
        interval = max(1, layout.interval)
        if !useMole {
            polling = Task.detached(priority: .utility) { [weak self, generation, interval] in
                var sampler = NativeReadings()
                var initial = true
                while !Task.isCancelled, let details = await self?.details {
                    let sample = sampler.read(processes: details.0, accessories: details.1)
                    if Task.isCancelled { return }
                    await self?.publish(sample, generation: generation)
                    try? await Task.sleep(for: .milliseconds(initial ? 450 : interval * 1000))
                    initial = false
                }
            }
            return
        }
        guard let url = MoleCLI.executable else {
            message = "Install Mole with brew install mole to see live readings."
            return
        }
        let watcher = MoleCLI.command(url, ["status", "--watch", "--interval", "\(interval)s"])
        let pipe = Pipe()
        watcher.standardOutput = pipe
        do { try watcher.run() } catch { message = error.localizedDescription; return }
        process = watcher
        Task.detached { [weak self] in
            defer { if watcher.isRunning { watcher.terminate() } }
            do {
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard let self else { return }
                    var sample = try JSONDecoder().decode(MacSample.self, from: Data(line.utf8))
                    sample.deviceUsage = MacSample.gpuUtilization()
                    await self.receive(sample, from: watcher)
                }
            } catch {}
            await self?.receive(nil, from: watcher)
        }
    }

    private func receive(_ next: MacSample?, from source: Process) {
        guard source === process else { return }
        guard let next else {
            sample = nil
            process = nil
            message = "Live readings stopped. Check your Mole installation and try again."
            return
        }
        publish(next, generation: generation)
    }

    private func publish(_ next: MacSample, generation id: UUID) {
        guard id == generation else { return }
        var next = next
        next.interfaceFilter = layout.selectedInterface
        next.volumeFilter = layout.selectedVolume
        next.fahrenheit = layout.fahrenheit
        next.selectedSensor = layout.sensor
        sample = next
        checkAlerts(next)
        var points = history
        for key in Reading.allCases {
            if let n = next.value(key) {
                points[key] = Array(((points[key] ?? []) + [n]).suffix(max(2, min(layout.historyCount ?? 120, 1200))))
            }
        }
        history = points
    }
}

extension MacSample {
    func rankedJobs(group: Bool, memory: Bool) -> [Job]? {
        guard let top_processes else { return nil }
        let jobs = group ? Dictionary(grouping: top_processes, by: \.name).map { name, members in
            Job(name: name, cpu: members.reduce(0) { $0 + $1.cpu },
                memory_bytes: members.reduce(0) { $0 + $1.memory_bytes })
        } : top_processes
        return jobs.sorted {
            let a = memory ? $0.memory_bytes : $0.cpu
            let b = memory ? $1.memory_bytes : $1.cpu
            return a == b ? $0.name < $1.name : a > b
        }
    }
}
