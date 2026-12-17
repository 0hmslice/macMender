import SwiftUI

extension Reading {
    var tint: Color {
        switch self {
        case .power: .yellow
        case .cpu: .cyan
        case .memory: .pink
        case .network: .mint
        case .battery: .green
        case .temperature: .orange
        case .disk, .storage: Color(red: 0.71, green: 0.61, blue: 1)
        case .fans, .gpu: Color(red: 0.34, green: 0.66, blue: 1)
        }
    }
}

struct StatsSettings: View {
    @ObservedObject var stats: MacStats
    @State private var token = UUID()

    var body: some View {
        SettingsPage(section: .statistics) {
            Section {
                Toggle("Show live readings beside the M", isOn: $stats.layout.enabled)
                Picker("Refresh every", selection: $stats.layout.interval) {
                    ForEach([1, 2, 3, 5, 10, 30], id: \.self) { n in Text("\(n) s").tag(n) }
                }
                if let message = stats.message {
                    HStack { Text(message).textSelection(.enabled); Spacer(); Button("Retry") { stats.reconcile() } }
                } else if stats.paused { Text("Monitoring is paused.") }
            } footer: {
                Text("Click a reading for System Stats or the M for Quick Controls. Fewer readings leave more menu bar space. Faster updates use more power.")
            }
            StatsStyleGallery(stats: stats)
            Section {
                ForEach(stats.layout.order) { item in
                    HStack(spacing: 10) {
                        SettingsIconTile(systemImage: item.icon, tint: item.tint)
                        Text(item.rawValue)
                        Spacer()
                        Text(stats.sample?.summary(item) ?? "—").monospacedDigit().foregroundStyle(.secondary)
                        Menu {
                            ForEach(StatsWidget.allCases) { style in
                                Button {
                                    stats.layout.setStyle(style, for: item)
                                } label: {
                                    Label(style.rawValue, systemImage: (stats.layout.widgets?[item.id] ?? .values) == style ? "checkmark" : style.symbol)
                                }
                            }
                        } label: {
                            Text((stats.layout.widgets?[item.id] ?? .values).rawValue).font(.callout)
                        }.menuStyle(.borderlessButton).fixedSize().help("Menu bar style for \(item.id)")
                        .accessibilityLabel("\(item.id) menu bar style")
                        picker(item, "Bar", \.strip)
                        picker(item, "Panel", \.panel)
                        moveButton(item, step: -1)
                        moveButton(item, step: 1)
                    }
                }
            } header: { Text("Readings and order") }
            StatsOptions(stats: stats)
            Section {
                Toggle("Use Mole for additional sensor readings", isOn: Binding(
                    get: { stats.layout.useMole == true }, set: { stats.layout.useMole = $0 }
                ))
                Text("Optional. Mole can request Finder access to check disk capacity. With this off, macMender reads system activity directly.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Top processes", isOn: $stats.layout.processes)
                Toggle("Group processes with the same name", isOn: Binding(
                    get: { stats.layout.groupProcesses == true }, set: { stats.layout.groupProcesses = $0 }
                ))
                Toggle("Connected Bluetooth devices", isOn: $stats.layout.accessories)
                Button("Restore Default Layout") { stats.layout = StatsLayout() }
            } footer: { Text("A dash means your Mac hasn’t reported a reading. Graphs keep the selected number of readings in memory.") }
        }
        .onAppear { stats.observe(token, visible: true) }
        .onDisappear { stats.observe(token, visible: false) }
    }

    private func picker(_ item: Reading, _ name: String, _ key: WritableKeyPath<StatsLayout, Set<Reading>>) -> some View {
        Toggle(name, isOn: Binding(get: { stats.layout[keyPath: key].contains(item) }, set: { on in
            if on { stats.layout[keyPath: key].insert(item) } else { stats.layout[keyPath: key].remove(item) }
        })).toggleStyle(.checkbox).accessibilityLabel("\(item.rawValue) in \(name)")
    }

    private func moveButton(_ item: Reading, step: Int) -> some View {
        let index = stats.layout.order.firstIndex(of: item) ?? 0
        return Button {
            stats.layout.order.swapAt(index, index + step)
        } label: { Image(systemName: step < 0 ? "chevron.up" : "chevron.down") }
        .buttonStyle(.borderless).disabled(!stats.layout.order.indices.contains(index + step))
        .help("Move \(item.rawValue) \(step < 0 ? "up" : "down")")
    }
}

struct StatsDashboard: View {
    @ObservedObject var stats: MacStats
    @Namespace private var glass
    @State private var token = UUID()
    @Binding var expanded: Reading?
    @Binding var sortMemory: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlPanelTint) private var glassTint

    var body: some View {
        VStack(spacing: 10) {
            if let sample = stats.sample {
                let keys = stats.layout.order.filter { stats.layout.panel.contains($0) && ($0 != .fans || sample.value(.fans) != nil) }
                ForEach(Array(stride(from: 0, to: keys.count, by: 2)), id: \.self) { i in
                    let row = Array(keys[i..<min(i + 2, keys.count)])
                    HStack(spacing: 10) {
                        ForEach(row) { key in tile(key, sample) }
                    }.modifier(ControlPanelRowEntrance(row: i / 2))
                    if let expanded, row.contains(expanded) {
                        detail(expanded, sample)
                    }
                }
                if let zones = stats.layout.zones, !zones.isEmpty {
                    StatsClocks(zones: zones).padding(16).controlPanelGlass(radius: 22, id: "clocks", in: glass)
                }
                if stats.layout.processes, let jobs = sample.rankedJobs(group: stats.layout.groupProcesses == true, memory: sortMemory), !jobs.isEmpty {
                    VStack(spacing: 6) {
                        HStack {
                            Label("Top Processes", systemImage: "waveform.path.ecg").bold()
                            Spacer()
                            Button(sortMemory ? "Memory" : "CPU") { sortMemory.toggle() }
                                .buttonStyle(.plain).foregroundStyle(.cyan).help("Switch between CPU and memory")
                        }
                        ForEach(Array(jobs.prefix(stats.layout.processCount ?? 3).enumerated()), id: \.offset) { _, job in
                            HStack {
                                Text(job.name).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(sortMemory ? bytes(job.memory_bytes) : String(format: "%.1f%%", job.cpu)).monospacedDigit()
                            }.font(.caption)
                        }
                    }.padding(.horizontal, 18).padding(.vertical, 12)
                        .controlPanelGlass(radius: 23, id: "jobs", in: glass)
                }
                if stats.layout.accessories, let devices = sample.bluetooth?.filter(\.connected), !devices.isEmpty {
                    VStack {
                        ForEach(Array(devices.enumerated()), id: \.offset) { _, device in
                            LabeledContent(device.name, value: device.battery.isEmpty ? "Connected" : device.battery)
                        }
                    }.padding(16).controlPanelGlass(radius: 22, id: "devices", in: glass)
                }
                if keys.isEmpty { Text("Choose readings in Customize.").padding().controlPanelGlass(radius: 20, id: "empty", in: glass) }
            } else {
                VStack {
                    Text(stats.paused ? "Monitoring paused" : stats.message ?? "Reading system activity…")
                    if stats.message != nil { Button("Retry") { stats.reconcile() } }
                }.frame(maxWidth: .infinity).padding().controlPanelGlass(radius: 22, id: "waiting", in: glass)
            }
        }
        .environment(\.controlPanelTint, max(0.42, glassTint))
        .onAppear { stats.observe(token, visible: true) }
        .onDisappear { stats.observe(token, visible: false) }
    }

    private func bytes(_ n: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .memory)
    }

    private func tile(_ key: Reading, _ sample: MacSample) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { expanded = expanded == key ? nil : key }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Image(systemName: key.icon).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(key.tint).frame(width: 25, height: 25)
                        .background(key.tint.opacity(0.19), in: .circle)
                    Text(key.rawValue).font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary).rotationEffect(.degrees(expanded == key ? 180 : 0))
                }
                HStack(alignment: .center, spacing: 6) {
                    let dual = key == .disk || key == .network
                    if dual, sample.value(key) != nil {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(sample.lines(key), id: \.self) { line in
                                Text(line + "B/s").font(.system(size: 12, weight: .medium)).monospacedDigit()
                            }
                        }.fixedSize()
                    } else {
                        Text(sample.summary(key)).font(.system(size: 21, weight: .semibold, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
                    }
                    Spacer(minLength: 0)
                    ReadingGraph(points: Array((stats.history[key] ?? []).suffix(40)), key: key, compact: true)
                        .frame(width: 52, height: 27)
                }.frame(height: 31)
            }.padding(.horizontal, 15).frame(maxWidth: .infinity, minHeight: 82)
                .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                .contentShape(.rect)
        }.buttonStyle(ControlPanelButtonStyle())
            .controlPanelGlass(radius: 25, id: key.id, in: glass)
            .accessibilityHint("Show reading history and details")
    }

    private func detail(_ key: Reading, _ s: MacSample) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(key.rawValue).bold()
                Spacer()
                Text("\(stats.history[key]?.count ?? 0) readings · every \(stats.layout.interval) s").foregroundStyle(.secondary)
            }
            ReadingGraph(points: stats.history[key] ?? [], key: key).frame(height: 60)
            if s.value(key) == nil { Text("No reading reported by this Mac.") }
            switch key {
            case .cpu:
                if let load = s.cpu.load1 { Text(String(format: "One-minute load  %.2f", load)) }
                if let cores = s.cpu.per_core {
                    HStack { ForEach(cores.indices, id: \.self) { i in
                        ProgressView(value: min(100, max(0, cores[i])), total: 100)
                            .help("Core \(i + 1) • \(Int(cores[i]))%")
                    } }
                }
                if let up = s.uptime { Text("Uptime  \(up)") }
            case .memory:
                Text("\(bytes(s.memory.used)) of \(bytes(s.memory.total))  •  Swap \(bytes(s.memory.swap_used))")
                ForEach((s.memoryDetails ?? [:]).keys.sorted(), id: \.self) { name in
                    LabeledContent(name, value: bytes(s.memoryDetails?[name] ?? 0))
                }
                if let pressure = s.memory.pressure { Text("Memory pressure  \(pressure)") }
            case .battery:
                if let b = s.batteries?.first {
                    if let capacity = b.capacity { LabeledContent("Maximum capacity", value: String(format: "%.0f%%", capacity)) }
                    if let time = b.time_left, time != "0:00" { LabeledContent("Estimated time", value: time) }
                    Text([b.status, b.health, b.cycle_count.map { "\($0) cycles" }].compactMap { $0 }.joined(separator: "  •  "))
                }
            case .storage:
                if let d = s.drive { Text("\(bytes(d.total - d.used)) free of \(bytes(d.total))") }
                ForEach(s.disks ?? [], id: \.mount) { drive in
                    LabeledContent(drive.mount == "/" ? "Startup disk" : drive.mount, value: String(format: "%.1f%% used", drive.used_percent))
                }
            case .gpu:
                if let gpu = s.gpu?.first { Text(gpu.name) }
                gpuBreakdown(s)
            case .network:
                ConnectionSummary(host: stats.layout.latencyHost ?? "")
                Text("Upload ↑ and download ↓ • combined history")
                ForEach(s.links ?? [], id: \.name) { link in
                    if let name = link.name {
                        LabeledContent(name, value: "↑ " + MacSample.rate(link.tx_rate_mbs) + "B/s   ↓ " + MacSample.rate(link.rx_rate_mbs) + "B/s")
                        if let totals = s.networkTotals?[name], totals.count == 2 {
                            LabeledContent("Since monitoring began", value: "↑ " + bytes(totals[1]) + "   ↓ " + bytes(totals[0])).foregroundStyle(.secondary)
                        }
                    }
                }
            case .disk: Text("Read and write speeds • combined history")
            case .power:
                ForEach(["System", "Input", "Voltage"], id: \.self) { name in
                    if let n = s.sensors?[name] {
                        LabeledContent(name, value: String(format: "%.2f", n) + (name == "Voltage" ? " V" : " W"))
                    }
                }
            case .temperature:
                ForEach(["CPU", "GPU", "Battery", "SSD"], id: \.self) { name in
                    if let n = s.sensors?[name] { LabeledContent(name, value: s.degrees(n)) }
                }
                Text("CPU and GPU values average available thermal zones.").foregroundStyle(.secondary)
            case .fans:
                ForEach((s.sensors ?? [:]).keys.filter { $0.hasPrefix("Fan ") }.sorted(), id: \.self) { name in
                    LabeledContent(name, value: String(format: "%.0f rpm", s.sensors?[name] ?? 0))
                }
            }
        }.font(.callout).padding(18).controlPanelGlass(radius: 24, id: "detail", in: glass)
    }

    private func gpuBreakdown(_ sample: MacSample) -> some View {
        ForEach(["Renderer Utilization %", "Tiler Utilization %"], id: \.self) { name in
            if let n = sample.gpuDetails?[name] {
                LabeledContent(String(name.dropLast(2)), value: String(format: "%.0f%%", n))
            }
        }
    }
}

private struct ConnectionSummary: View {
    let host: String
    @StateObject private var connection = NetworkActivity()
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(connection.route)
            if !host.isEmpty {
                LabeledContent(host, value: connection.latency ?? "Checking…")
                if connection.samples.count > 1 {
                    ReadingGraph(points: connection.samples, key: .network).frame(height: 24)
                }
            }
        }
        .onAppear { connection.start(host: host) }
        .onDisappear { connection.stop() }
    }
}
