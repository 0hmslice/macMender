import SwiftUI

struct StatsOptions: View {
    @ObservedObject var stats: MacStats
    @State private var host = ""
    @State private var query = ""
    private var zones: [String] { stats.layout.zones ?? [] }

    var body: some View {
        Section("Details") {
            Picker("Graph history", selection: Binding(get: { stats.layout.historyCount ?? 120 }, set: { stats.layout.historyCount = $0 })) {
                ForEach([30, 60, 120, 300, 600, 1200], id: \.self) { count in
                    Text("\(count) readings").tag(count)
                }
            }
            Picker("Top processes", selection: Binding(get: { stats.layout.processCount ?? 3 }, set: { stats.layout.processCount = $0 })) {
                ForEach([3, 5, 8, 10], id: \.self) { count in Text("\(count)").tag(count) }
            }
            Picker("Temperature", selection: Binding(get: { stats.layout.fahrenheit ?? false }, set: { stats.layout.fahrenheit = $0 })) {
                Text("Celsius").tag(false)
                Text("Fahrenheit").tag(true)
            }
            Picker("Temperature source", selection: $stats.layout.sensor) {
                Text("Automatic").tag(String?.none)
                ForEach(["CPU", "GPU", "Battery", "SSD"], id: \.self) { key in
                    if stats.sample?.sensors?[key] != nil || stats.layout.sensor == key { Text(key).tag(Optional(key)) }
                }
            }
            Picker("Network", selection: $stats.layout.selectedInterface) {
                Text("All interfaces").tag(String?.none)
                ForEach(interfaces, id: \.self) { name in Text(name).tag(Optional(name)) }
            }
            Picker("Storage", selection: $stats.layout.selectedVolume) {
                Text("Startup disk").tag(String?.none)
                ForEach(volumes, id: \.self) { name in Text(name).tag(Optional(name)) }
            }
        }
        Section {
            HStack {
                TextField("HTTPS host", text: $host, prompt: Text("example.com"))
                    .onAppear { host = stats.layout.latencyHost ?? "" }
                    .onChange(of: stats.layout.latencyHost) { host = stats.layout.latencyHost ?? "" }
                Button("Apply") { stats.layout.latencyHost = host }
                    .disabled(NetworkActivity.endpoint(host) == nil || stats.layout.latencyHost == host)
                Button("Off") { stats.layout.latencyHost = nil; host = "" }
                    .disabled(stats.layout.latencyHost == nil)
            }
        } header: { Text("Network response time") } footer: {
            Text("Optional. While Network details are open, macMender checks the host you choose every ten seconds with an HTTPS HEAD request. The host can see your IP address.")
        }
        Section {
            ForEach([Reading.cpu, .gpu, .memory, .storage, .battery, .temperature]) { key in alertRow(key) }
            if let error = stats.alertError { Text(error).foregroundStyle(.secondary) }
        } header: { Text("Notifications") } footer: {
            Text("Alerts monitor in the background. A threshold must hold for 15 seconds. Another alert requires recovery by three points. Pause macMender to suspend monitoring.")
        }
        Section("World clocks") {
            ForEach(zones, id: \.self) { zone in
                HStack {
                    Text(zone.replacingOccurrences(of: "_", with: " "))
                    Spacer()
                    Button("Remove") { stats.layout.zones = zones.filter { $0 != zone } }
                }
            }
            TextField("Add a city or time zone", text: $query)
            if !query.isEmpty {
                ForEach(TimeZone.knownTimeZoneIdentifiers.filter {
                    $0.replacingOccurrences(of: "_", with: " ").localizedStandardContains(query) && !zones.contains($0)
                }.prefix(8), id: \.self) { zone in
                    Button { stats.layout.zones = zones + [zone]; query = "" } label: {
                        Label(zone.replacingOccurrences(of: "_", with: " "), systemImage: "plus.circle")
                    }.buttonStyle(.borderless)
                }
            }
        }
    }

    private var interfaces: [String] {
        var ids = Set(stats.sample?.network?.compactMap(\.name) ?? [])
        if let selected = stats.layout.selectedInterface { ids.insert(selected) }
        return ids.sorted()
    }
    private var volumes: [String] {
        var ids = Set(stats.sample?.disks?.map(\.mount) ?? [])
        if let selected = stats.layout.selectedVolume { ids.insert(selected) }
        ids.remove("/")
        return ids.sorted()
    }

    private func alertRow(_ key: Reading) -> some View {
        let active = stats.layout.alerts?[key.id] != nil
        let threshold = Binding<Double>(get: { stats.layout.alerts?[key.id] ?? 90 }, set: { stats.layout.alerts?[key.id] = $0 })
        return HStack {
            Toggle(key == .battery ? "Low battery" : key == .temperature ? "High CPU temperature" : "High " + key.id,
                   isOn: Binding(get: { active }, set: { enabled in
                if enabled { Task { await stats.enableAlert(key) } }
                else { stats.layout.alerts?[key.id] = nil }
            })).toggleStyle(.checkbox)
            Spacer()
            if active {
                Text("\(Int(threshold.wrappedValue))" + (key == .temperature ? "°C" : "%")).monospacedDigit()
                Stepper("Threshold", value: threshold, in: 5...100, step: 5).labelsHidden()
            }
        }
    }
}

struct StatsClocks: View {
    let zones: [String]
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 9) {
                ForEach(zones, id: \.self) { id in
                    if let zone = TimeZone(identifier: id) {
                        let hour = Calendar.current.dateComponents(in: zone, from: context.date).hour ?? 0
                        let day = (7...18).contains(hour)
                        HStack {
                            Image(systemName: day ? "sun.max.fill" : "moon.fill").foregroundStyle(day ? .yellow : .indigo)
                            Text(id.components(separatedBy: "/").last?.replacingOccurrences(of: "_", with: " ") ?? id)
                            Spacer()
                            Text(context.date, format: .dateTime.weekday().hour().minute()).environment(\.timeZone, zone).monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}
