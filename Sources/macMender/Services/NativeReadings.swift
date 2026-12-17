import Foundation
import IOKit
import Darwin

/// One sampler per monitoring session. Previous counters never cross a sleep or pause.
struct NativeReadings {
    private var lastTime = 0.0
    private var lastCPU: [[UInt32]] = []
    private var lastNetwork: [UInt32: (UInt64, UInt64)] = [:]
    private var lastDrives: [UInt64: (UInt64, UInt64)] = [:]
    private var lastProcesses: [Int32: UInt64] = [:]
    private var devices: [MacSample.Accessory]?
    private var lastBluetooth = -Double.infinity
    private var drives = [MacSample.Drive]()
    private var totals = [String: [Double]]()
    private let hardware = HardwareSensors()
    private var ram = [String: Double]()
    private var lastStorage = -Double.infinity

    mutating func read(processes: Bool, accessories: Bool) -> MacSample {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(now - lastTime, 0.001)
        lastTime = now
        let cpu = processor()
        let accelerator = Self.service("IOAccelerator")
        let performance = accelerator["PerformanceStatistics"] as? [String: Any]
        let gpu = performance?["Device Utilization %"] as? Double
        let gpuName = accelerator["model"] as? String ?? "Graphics processor"
        let sensors = hardware?.snapshot() ?? [:]
        let memory = memoryUsage()
        let net = interfaces(elapsed)
        let io = storageActivity(elapsed)
        let battery = Self.service("AppleSmartBattery")
        let telemetry = battery["PowerTelemetryData"] as? [String: Any]
        let power = sensors["System"] ?? (telemetry?["SystemLoad"] as? Double).map { $0 / 1000 }
        let temp = sensors["Battery"] ?? (battery["Temperature"] as? Double).map { $0 / 100 }
        let charging = battery["IsCharging"] as? Bool == true
        let plugged = battery["ExternalConnected"] as? Bool == true
        var charge = (battery["CurrentCapacity"] as? Double).map {
            MacSample.Battery(percent: $0, status: charging ? "Charging" : plugged ? "Plugged in" : "On battery",
                              health: battery["BatteryHealth"] as? String, cycle_count: battery["CycleCount"] as? Int)
        }
        if let max = battery["AppleRawMaxCapacity"] as? Double, let design = battery["DesignCapacity"] as? Double, design > 0 {
            charge?.capacity = max / design * 100
        }
        if let time = battery["TimeRemaining"] as? Int, time > 0 && time < 65535 {
            charge?.time_left = "\(time / 60)h \(time % 60)m"
        }
        if now - lastStorage > 30 {
            lastStorage = now
            let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsLocalKey], options: [.skipHiddenVolumes]) ?? []
            let external = mounted.filter { $0.path.hasPrefix("/Volumes/") && (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true }
            drives = ([URL(fileURLWithPath: NSHomeDirectory())] + external).compactMap { url in
                let volume = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
                guard let total = volume?.volumeTotalCapacity, total > 0,
                      let free = volume?.volumeAvailableCapacityForImportantUsage ?? volume?.volumeAvailableCapacity.map(Int64.init) else { return nil }
                let used = max(0, Double(total) - Double(free))
                return .init(mount: url.path == NSHomeDirectory() ? "/" : url.path, used_percent: used / Double(total) * 100, used: used, total: Double(total))
            }
        }
        let jobs = processes ? runningJobs(elapsed) : nil
        if !processes { lastProcesses.removeAll() }
        if accessories, now - lastBluetooth > 60 {
            lastBluetooth = now
            devices = SystemProfiler.read("SPBluetoothDataType").flatMap(BluetoothStatus.init(systemProfile:))?.connected.map {
                .init(name: $0.name, battery: $0.batteryPercentage.map { "\($0)%" } ?? "", connected: true)
            }
        }
        let uptime = Int(now)
        var sample = MacSample(cpu: cpu, memory: memory, gpu: [.init(name: gpuName, usage: gpu)], disks: drives, disk_io: io, network: net,
                         batteries: charge.map { [$0] }, thermal: .init(system_power: power, cpu_temp: sensors["CPU"], gpu_temp: sensors["GPU"], battery_temp: temp, fan_speed: sensors["Fan 1"]),
                         bluetooth: devices, top_processes: jobs, uptime: "\(uptime / 86400)d \(uptime / 3600 % 24)h \(uptime / 60 % 60)m", deviceUsage: gpu)
        sample.sensors = sensors
        sample.networkTotals = totals
        sample.memoryDetails = ram
        sample.gpuDetails = performance?.compactMapValues { $0 as? Double }
        return sample
    }

    private static func service(_ name: String) -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(name))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, nil, 0) == KERN_SUCCESS else { return [:] }
        return properties?.takeRetainedValue() as? [String: Any] ?? [:]
    }

    private mutating func processor() -> MacSample.CPU {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var length: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &length) == KERN_SUCCESS,
              let info else { return .init(usage: 0, per_core: nil, load1: nil) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(length) * 4) }
        var previous = [[UInt32]]()
        var cores = [Double]()
        for i in 0..<Int(count) {
            let ticks = (0..<Int(CPU_STATE_MAX)).map { UInt32(bitPattern: info[i * Int(CPU_STATE_MAX) + $0]) }
            previous.append(ticks)
            let old = i < lastCPU.count ? lastCPU[i] : [UInt32](repeating: 0, count: ticks.count)
            let delta = zip(ticks, old).map { Double($0 &- $1) }
            let all = delta.reduce(0, +)
            cores.append(all > 0 ? 100 * (1 - delta[Int(CPU_STATE_IDLE)] / all) : 0)
        }
        lastCPU = previous
        var load: Double = 0
        _ = getloadavg(&load, 1)
        return .init(usage: cores.reduce(0, +) / Double(max(1, cores.count)), per_core: cores, load1: load)
    }

    private mutating func memoryUsage() -> MacSample.Memory {
        var vm = vm_statistics64()
        var length = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        _ = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(length)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &length)
            }
        }
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        let pages = Double(vm.internal_page_count) + Double(vm.wire_count) + Double(vm.compressor_page_count) - Double(vm.purgeable_count)
        let used = min(total, max(0, pages * Double(getpagesize())))
        ram = ["Wired": Double(vm.wire_count), "Compressed": Double(vm.compressor_page_count),
               "Cached files": Double(vm.external_page_count), "Purgeable": Double(vm.purgeable_count)].mapValues { $0 * Double(getpagesize()) }
        var swap = xsw_usage()
        var size = MemoryLayout.size(ofValue: swap)
        sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        var pressure: Int32 = 0
        size = MemoryLayout.size(ofValue: pressure)
        sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, nil, 0)
        return .init(used_percent: used * 100 / total, used: used, total: total, swap_used: Double(swap.xsu_used),
                     pressure: [1: "Normal", 2: "Warning", 4: "Critical"][pressure])
    }

    static func rate(_ count: UInt64, since old: UInt64?, seconds: Double) -> Double {
        guard let old, count >= old, seconds > 0 else { return 0 }
        return Double(count - old) / seconds / 1_048_576
    }

    private mutating func interfaces(_ seconds: Double) -> [MacSample.Interface]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0 else { return nil }
        var data = Data(count: length)
        let result = data.withUnsafeMutableBytes { sysctl(&mib, 6, $0.baseAddress, &length, nil, 0) }
        guard result == 0 else { return nil }
        var next = [UInt32: (UInt64, UInt64)]()
        var rates = [MacSample.Interface]()
        var offset = 0
        while offset + MemoryLayout<if_msghdr2>.size <= length {
            let msg = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self) }
            guard msg.ifm_msglen > 0 else { break }
            offset += Int(msg.ifm_msglen)
            guard msg.ifm_type == RTM_IFINFO2, msg.ifm_flags & IFF_UP != 0,
                  msg.ifm_data.ifi_type == IFT_ETHER || msg.ifm_data.ifi_type == IFT_PPP else { continue }
            let id = UInt32(msg.ifm_index)
            let pair = (msg.ifm_data.ifi_ibytes, msg.ifm_data.ifi_obytes)
            var buffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            guard let name = if_indextoname(id, &buffer).map({ String(cString: $0) }) else { continue }
            let rx = Self.rate(pair.0, since: lastNetwork[id]?.0, seconds: seconds)
            let tx = Self.rate(pair.1, since: lastNetwork[id]?.1, seconds: seconds)
            rates.append(.init(rx_rate_mbs: rx, tx_rate_mbs: tx, name: name))
            totals[name, default: [0, 0]][0] += rx * seconds * 1_048_576
            totals[name, default: [0, 0]][1] += tx * seconds * 1_048_576
            next[id] = pair
        }
        lastNetwork = next
        return rates
    }

    private mutating func storageActivity(_ seconds: Double) -> MacSample.IO? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var next = [UInt64: (UInt64, UInt64)]()
        var read = 0.0, write = 0.0
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS,
                  let values = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any],
                  let r = values["Bytes (Read)"] as? UInt64, let w = values["Bytes (Write)"] as? UInt64 else { continue }
            read += Self.rate(r, since: lastDrives[id]?.0, seconds: seconds)
            write += Self.rate(w, since: lastDrives[id]?.1, seconds: seconds)
            next[id] = (r, w)
        }
        lastDrives = next
        return next.isEmpty ? nil : .init(read_rate: read, write_rate: write)
    }

    private mutating func runningJobs(_ seconds: Double) -> [MacSample.Job] {
        let capacity = Int(proc_listallpids(nil, 0)) + 128
        var ids = [Int32](repeating: 0, count: capacity)
        let count = proc_listallpids(&ids, Int32(capacity * 4))
        var next = [Int32: UInt64]()
        var result = [MacSample.Job]()
        for pid in ids.prefix(max(0, min(capacity, Int(count)))) where pid > 0 {
            var task = proc_taskinfo()
            let size = Int32(MemoryLayout.size(ofValue: task))
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, size) == size else { continue }
            let ticks = task.pti_total_user + task.pti_total_system
            next[pid] = ticks
            guard let old = lastProcesses[pid], ticks >= old else { continue }
            var name = [CChar](repeating: 0, count: 256)
            let n = proc_name(pid, &name, 256)
            guard n > 0 else { continue }
            result.append(.init(name: String(decoding: name.prefix(Int(n)).map { UInt8(bitPattern: $0) }, as: UTF8.self),
                                cpu: Double(ticks - old) / seconds / 10_000_000, memory_bytes: Double(task.pti_resident_size)))
        }
        lastProcesses = next
        return result
    }
}
