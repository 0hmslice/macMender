import Foundation
import Testing
@testable import macMender

@Test func reviewFitsEachDisplayAndLeavesDesktopVisible() {
    for visible in [CGRect(x: -1470, y: 484, width: 1470, height: 902),
                    CGRect(x: 0, y: 55, width: 2560, height: 1360),
                    CGRect(x: 0, y: 0, width: 1024, height: 700)] {
        let frame = CaptureSession.editorFrame(in: visible)
        #expect(visible.insetBy(dx: 30, dy: 30).contains(frame))
        #expect(abs(frame.midX - visible.midX) <= 1)
        #expect(abs(frame.midY - visible.midY) <= 1)
    }
}

@Test func sampleShowsHardwareSourcesAndTwoWaySpeeds() throws {
    let fixture = """
    {"cpu":{"usage":19},"memory":{"used_percent":50,"used":10,"total":20,"swap_used":0},
    "gpu":[{"name":"M2","usage":-1}],"thermal":{"cpu_temp":0,"battery_temp":32.4},
    "disk_io":{"read_rate":2,"write_rate":1},"network":[{"rx_rate_mbs":3,"tx_rate_mbs":1}]}
    """
    var sample = try JSONDecoder().decode(MacSample.self, from: Data(fixture.utf8))
    #expect(sample.value(.gpu) == nil)
    sample.deviceUsage = 4
    #expect(sample.summary(.gpu) == "4%")
    #expect(sample.summary(.temperature) == "Battery 32°C")
    #expect(sample.lines(.network) == ["↑ 1.0M", "↓ 3.0M"])
    #expect(sample.lines(.disk) == ["R 2.0M", "W 1.0M"])
}

@Test func previewKeepsMoleGroupsAndIgnoresComments() {
    let report = MolePreview("# hint\n=== Logs ===\n/path/a b  # 2MB\n=== Other ===\n# example  # 1MB\n# Potential cleanup: 2MB\n")
    #expect(report.potential == "2MB")
    #expect(report.groups.count == 1)
    #expect(report.groups.first?.lines == ["/path/a b  # 2MB"])
}

@Test func cleanupRejectsOutsidePathsLinksAndReplacements() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    let downloads = home.appendingPathComponent("Downloads")
    try fm.createDirectory(at: downloads, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: home) }
    func inspect(_ url: URL) -> CleanupItem? { CleanupItem.inspect(url, size: 4, area: .installers, home: home) }
    let disk = downloads.appendingPathComponent("Test.dmg")
    let outside = home.appendingPathComponent("Keep.dmg")
    let link = downloads.appendingPathComponent("Link.pkg")
    let other = downloads.appendingPathComponent("Memo.txt")
    try Data("test".utf8).write(to: disk)
    try Data("test".utf8).write(to: other)
    try fm.createSymbolicLink(at: link, withDestinationURL: disk)
    let original = try #require(inspect(disk))
    #expect(inspect(link) == nil)
    #expect(inspect(other) == nil)
    try fm.moveItem(at: disk, to: outside)
    #expect(inspect(outside) == nil)
    try Data("test".utf8).write(to: disk)
    #expect(inspect(disk) != original)
}

@Test @MainActor func statsPreferencesRoundTripWithoutStartingMonitoring() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let stats = MacStats(defaults: defaults)
    stats.layout.order.swapAt(1, 3)
    stats.layout.strip.remove(.cpu)
    stats.layout.interval = 10
    #expect(MacStats(defaults: defaults).layout == stats.layout)
}

@Test func countersIgnoreNewDevicesAndResets() {
    #expect(NativeReadings.rate(1_048_576, since: nil, seconds: 1) == 0)
    #expect(NativeReadings.rate(1, since: 2, seconds: 1) == 0)
    #expect(NativeReadings.rate(2_097_153, since: 1, seconds: 2) == 1)
}

@Test func thresholdsRequireSustainedUseAndRecovery() {
    var gate = StatsAlertGate()
    let start = Date()
    func high(_ value: Double?, _ second: Double) -> Bool {
        gate.evaluate(.cpu, value: value, limit: 90, at: start.addingTimeInterval(second))
    }
    #expect(!high(99, 0))
    #expect(!high(89, 10))
    #expect(!high(91, 15))
    #expect(high(91, 30))
    #expect(!high(89, 40))
    #expect(!high(98, 41))
    #expect(!high(98, 61))
    #expect(!high(85, 65))
    #expect(!high(96, 66))
    #expect(high(96, 81))
    let first = gate.evaluate(.battery, value: 18, limit: 20, at: start)
    #expect(!first)
    let sustained = gate.evaluate(.battery, value: 18, limit: 20, at: start.addingTimeInterval(15))
    #expect(sustained)
}

@Test func selectedInterfaceAndDriveDoNotSilentlyFallBack() throws {
    let json = """
    {"cpu":{"usage":19},"memory":{"used_percent":50,"used":10,"total":20,"swap_used":0},
    "network":[{"name":"en0","rx_rate_mbs":1,"tx_rate_mbs":2},{"name":"en4","rx_rate_mbs":5,"tx_rate_mbs":6}],
    "thermal":{"cpu_temp":50},"disks":[{"mount":"/","used_percent":55,"used":11,"total":20}]}
    """
    var sample = try JSONDecoder().decode(MacSample.self, from: Data(json.utf8))
    #expect(sample.value(.network) == 14)
    sample.interfaceFilter = "en4"
    #expect(sample.value(.network) == 11)
    sample.interfaceFilter = "en7"
    #expect(sample.value(.network) == nil)
    sample.volumeFilter = "/Volumes/Disconnected"
    #expect(sample.value(.storage) == nil)
    sample.fahrenheit = true
    #expect(sample.summary(.temperature) == "CPU 122°F")
}

@Test func networkTimingRequiresAnExplicitHost() {
    #expect(NetworkActivity.endpoint("example.com")?.absoluteString == "https://example.com/")
    for host in ["", "user@example.com", "https://example.com", "example.com/path", "a..example", "host.example:8080"] {
        #expect(NetworkActivity.endpoint(host) == nil)
    }
}

@Test func graphScalesAndGroupedProcesses() throws {
    #expect(StatsWidget.range(for: .cpu, values: [0, 1]) == 100)
    #expect(StatsWidget.range(for: .network, values: [0, 12]) == 12)
    let json = """
    {"cpu":{"usage":12},"memory":{"used_percent":50,"used":10,"total":20,"swap_used":0},
    "top_processes":[{"name":"One","cpu":2,"memory_bytes":4},{"name":"One","cpu":3,"memory_bytes":7},{"name":"Two","cpu":4,"memory_bytes":15}]}
    """
    let sample = try JSONDecoder().decode(MacSample.self, from: Data(json.utf8))
    #expect(sample.rankedJobs(group: true, memory: false)?.first?.cpu == 5)
    #expect(sample.rankedJobs(group: true, memory: true)?.first?.name == "Two")
    #expect(sample.rankedJobs(group: false, memory: false)?.count == 3)
}

@Test func widgetStylesStayIndependentAndRoundTrip() throws {
    var layout = StatsLayout()
    layout.setStyle(.meter, for: .cpu)
    layout.setStyle(.compact, for: .power)
    layout.setStyle(.area, for: .network)
    let saved = try JSONDecoder().decode(StatsLayout.self, from: JSONEncoder().encode(layout))
    #expect(saved.widgets?["CPU"] == .meter)
    #expect(saved.widgets?["Power"] == .compact)
    #expect(saved.widgets?["Network"] == .area)
    #expect(saved.strip == StatsLayout().strip)
    #expect(saved.order == StatsLayout().order)
}

@Test @MainActor func menuBarStylesRenderAtTheirAllocatedWidths() throws {
    let json = """
    {"cpu":{"usage":42},"memory":{"used_percent":50,"used":10,"total":20,"swap_used":0}}
    """
    let sample = try JSONDecoder().decode(MacSample.self, from: Data(json.utf8))
    for style in StatsWidget.allCases {
        let image = StatsWidget.strip(keys: [.cpu, .fans], widgets: ["CPU":style, "Fans":style],
                                      sample: sample, history: [.cpu:[20, 65, 42]])
        #expect(image.size.width == 24 + style.width(for: .cpu) + style.width(for: .fans))
        #expect(image.isTemplate)
        #expect(image.tiffRepresentation != nil)
    }
}

@Test func bulkAppearanceAndClassicStatsPreserveMonitoringOptions() throws {
    var layout = StatsLayout()
    layout.interval = 10
    layout.strip = [.cpu]
    layout.panel = [.battery]
    layout.setStyle(.area, for: nil)
    layout.setColour(.custom(0.25, 0.5, 0.75), for: nil)
    #expect(Reading.allCases.allSatisfy { layout.widgets?[$0.id] == .area && layout.colours?[$0.id] == .custom(0.25, 0.5, 0.75) })
    #expect(layout.strip == [.cpu])
    layout.setColour(.load, for: .cpu)
    #expect(layout.colours?["GPU"] == .custom(0.25, 0.5, 0.75))
    #expect(try JSONDecoder().decode(StatsLayout.self, from: JSONEncoder().encode(layout)) == layout)
    layout.classicStats()
    #expect(layout.order.filter(layout.strip.contains) == [.power, .cpu, .gpu, .memory, .disk, .network])
    #expect(layout.widgets?["Power"] == .compact)
    #expect(layout.widgets?["Network"] == .values)
    #expect(layout.networkBits == true)
    #expect(layout.panel == [.battery] && layout.interval == 10)
    #expect(layout.widgets?["Battery"] == .area)
}

@Test @MainActor func colourAndNetworkUnitsInMenuBar() throws {
    let json = """
    {"cpu":{"usage":42},"memory":{"used_percent":50,"used":10,"total":20,"swap_used":0},
     "network":[{"rx_rate_mbs":2,"tx_rate_mbs":0.125}],"disk_io":{"read_rate":10,"write_rate":20}}
    """
    let sample = try JSONDecoder().decode(MacSample.self, from: Data(json.utf8))
    #expect(sample.barLines(.network, bits: true) == ["↑ 1.0 Mb/s", "↓ 16 Mb/s"])
    #expect(sample.barLines(.disk, bits: true) == ["R 10 MB/s", "W 20 MB/s"])
    #expect(sample.barLines(.network, bits: false) == ["↑ 128 KB/s", "↓ 2.0 MB/s"])
    for style in StatsWidget.allCases {
        let image = StatsWidget.strip(keys: [.cpu, .network], widgets: ["CPU": style],
            sample: sample, history: [.cpu: [12, 42]], colours: ["CPU": .metric, "Network": .direction], bits: true)
        #expect(!image.isTemplate)
        #expect(image.tiffRepresentation != nil)
    }
}

@Test func partialMoleScanOnlyKeepsCompleteEntries() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    let root = home.appendingPathComponent(CleanupArea.caches.relative)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: home) }
    for file in ["safe", "incomplete", "blocked"] {
        try Data("test".utf8).write(to: root.appendingPathComponent(file))
    }
    let json = """
    {"scan_status":"partial","entries":[
        {"path":"\(root.path)/safe","size":4,"scan_status":"complete"},
        {"path":"\(root.path)/safe","size":4,"scan_status":"complete"},
        {"path":"\(root.path)/incomplete","size":10,"scan_status":"partial"},
        {"path":"\(root.path)/blocked","scan_status":"unavailable"}]}
    """
    let scan = CleanupScan.read(Data(json.utf8), area: .caches, home: home)
    #expect(scan.items.map { $0.url.lastPathComponent } == ["safe"])
    #expect(scan.bytes == 4)
    #expect(scan.skipped == ["incomplete", "blocked"])
}

@Test func moleDistinguishesEmptyDeniedAndInvalidReports() {
    let empty = CleanupScan.read(Data(#"{"scan_status":"complete","entries":[]}"#.utf8), area: .builds)
    #expect(empty.items.isEmpty && empty.message == nil)
    let blocked = CleanupScan.read(Data(#"{"scan_status":"unavailable"}"#.utf8), area: .installers)
    #expect(blocked.denied && blocked.items.isEmpty)
    let invalid = CleanupScan.read(Data("invalid".utf8), area: .logs)
    #expect(invalid.message != nil && !invalid.denied)
}

@Test func molePreviewRejectsStaleReportsAndReadsNewOnes() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    #expect(MolePreview.updated(at: file, since: nil) == nil)
    try Data("# Potential cleanup: 12MB".utf8).write(to: file)
    let timestamp = try #require(MolePreview.modified(file))
    #expect(MolePreview.updated(at: file, since: timestamp) == nil)
    #expect(MolePreview.updated(at: file, since: nil)?.potential == "12MB")
}
