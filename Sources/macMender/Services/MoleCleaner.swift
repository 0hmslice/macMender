import Foundation

enum CleanupArea: String, CaseIterable, Identifiable, Sendable {
    case caches = "App caches", logs = "Logs", builds = "Xcode builds", installers = "Installers"
    var id: String { rawValue }
    var relative: String {
        switch self {
        case .caches: "Library/Caches"
        case .logs: "Library/Logs"
        case .builds: "Library/Developer/Xcode/DerivedData"
        case .installers: "Downloads"
        }
    }
    var symbol: String {
        switch self {
        case .caches: "tray.full.fill"
        case .logs: "doc.text.fill"
        case .builds: "hammer.fill"
        case .installers: "shippingbox.fill"
        }
    }
    var hint: String {
        switch self {
        case .caches: "Quit the affected apps first. Some apps may need to download offline content again."
        case .logs: "Keep recent logs if you’re investigating a crash."
        case .builds: "Close Xcode first. Projects will rebuild their indexes on the next launch."
        case .installers: "Only disk images and packages directly in Downloads are shown. Keep any you still need."
        }
    }
}

struct CleanupItem: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let area: CleanupArea
    let inode: UInt64
    let device: UInt64
    let modified: Date
    var id: URL { url }
    var formatted: String { ByteCountFormatter.string(fromByteCount: size, countStyle: .file) }

    static func inspect(_ url: URL, size: Int64, area: CleanupArea,
                        home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Self? {
        let root = home.appendingPathComponent(area.relative).standardizedFileURL
        guard size > 0, url.isFileURL, !url.lastPathComponent.hasPrefix("."),
              url.deletingLastPathComponent().path == root.path,
              url.standardizedFileURL.path == url.path, url.resolvingSymlinksInPath().path == url.path,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType, type == .typeRegular || type == .typeDirectory,
              let node = attrs[.systemFileNumber] as? UInt64, let dev = attrs[.systemNumber] as? UInt64,
              let date = attrs[.modificationDate] as? Date else { return nil }
        if area == .installers && (type != .typeRegular || !["dmg", "pkg"].contains(url.pathExtension.lowercased())) {
            return nil
        }
        return Self(url: url, size: size, area: area, inode: node, device: dev, modified: date)
    }
}

struct CleanupScan: Sendable {
    var items: [CleanupItem] = []
    var skipped: [String] = []
    var message: String?
    var denied = false
    var bytes: Int64 { items.reduce(0) { $0 + $1.size } }

    private struct Report: Decodable {
        struct Entry: Decodable { let path: String; let size: Int64?; let scan_status: String? }
        let entries: [Entry]?
        let scan_status: String
    }

    static func read(_ data: Data, area: CleanupArea,
                     home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Self {
        guard let report = try? JSONDecoder().decode(Report.self, from: data) else {
            return Self(message: "Mole returned an unreadable report. Check your Mole version and scan again.")
        }
        guard ["complete", "partial"].contains(report.scan_status) else {
            return Self(message: "Mole could not read ~/\(area.relative). Check folder access and try again.", denied: true)
        }
        var result = Self()
        var seen = Set<URL>()
        for entry in report.entries ?? [] {
            let url = URL(fileURLWithPath: entry.path)
            guard seen.insert(url).inserted else { continue }
            guard entry.scan_status == "complete", let size = entry.size else {
                result.skipped.append(url.lastPathComponent)
                continue
            }
            if let item = CleanupItem.inspect(url, size: size, area: area, home: home) {
                result.items.append(item)
            }
        }
        result.items.sort { $0.size > $1.size }
        if report.scan_status == "partial" && result.skipped.isEmpty {
            result.message = "Mole could only read part of this folder. Only complete results are shown."
        }
        return result
    }
}

@MainActor
final class MoleCleaner: ObservableObject {
    @Published var area = CleanupArea.caches {
        didSet { if oldValue != area { selected.removeAll(); notice = nil } }
    }
    @Published private(set) var results: [CleanupArea: CleanupScan] = [:]
    @Published private(set) var current: CleanupArea?
    @Published var selected = Set<URL>()
    @Published private(set) var busy = false
    @Published private(set) var notice: String?
    private var scanProcess: Process?
    var items: [CleanupItem] { results[area]?.items ?? [] }
    var choices: [CleanupItem] { items.filter { selected.contains($0.id) } }

    func cancel() {
        if let scanProcess, scanProcess.isRunning { scanProcess.terminate() }
        scanProcess = nil
        busy = false
        previewing = false
        current = nil
        notice = "Scan cancelled."
    }

    @Published private(set) var report: MolePreview?
    @Published private(set) var previewing = false

    func preview() {
        guard !busy else { return }
        guard let url = MoleCLI.executable else {
            notice = "Install Mole with brew install mole, then try again."
            return
        }
        let reportURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/mole/clean-list.txt")
        let previous = MolePreview.modified(reportURL)
        let process = MoleCLI.command(url, ["clean", "--dry-run"])
        let output = Pipe()
        process.standardOutput = output
        do { try process.run() } catch { notice = error.localizedDescription; return }
        scanProcess = process
        busy = true
        previewing = true
        report = nil
        notice = nil
        Task {
            let preview = await Task.detached(priority: .utility) { () -> MolePreview? in
                _ = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return MolePreview.updated(at: reportURL, since: previous)
            }.value
            guard scanProcess === process else { return }
            scanProcess = nil
            busy = false
            previewing = false
            report = preview
            if preview == nil {
                notice = "Mole didn’t supply a new clean-list.txt (exit \(process.terminationStatus)). No cleanup was performed."
            } else if process.terminationStatus != 0 {
                notice = "Mole exited with status \(process.terminationStatus). This preview may be incomplete."
            }
        }
    }

    func scan(all: Bool = false) {
        guard !busy else { return }
        guard let executable = MoleCLI.executable else {
            notice = "Install Mole with brew install mole, then scan again."
            return
        }
        let areas = all ? CleanupArea.allCases : [area]
        selected.removeAll()
        notice = nil
        busy = true
        Task {
            for location in areas {
                current = location
                let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(location.relative)
                let process = MoleCLI.command(executable, ["analyze", "--json", root.path])
                scanProcess = process
                let problem = await Task.detached(priority: .utility) { () -> CleanupScan? in
                    guard root.resolvingSymlinksInPath().path == root.path else {
                        return CleanupScan(message: "Skipped a redirected folder at ~/\(location.relative).")
                    }
                    do {
                        _ = try FileManager.default.contentsOfDirectory(atPath: root.path)
                    } catch {
                        let denied = (error as? CocoaError)?.code == .fileReadNoPermission
                        return CleanupScan(message: denied ? "macMender can’t read ~/\(location.relative)." :
                            "Couldn’t open ~/\(location.relative). " + error.localizedDescription, denied: denied)
                    }
                    return nil
                }.value
                guard scanProcess === process else { return }
                scanProcess = nil
                if let problem {
                    results[location] = problem
                    continue
                }
                let pipe = Pipe()
                process.standardOutput = pipe
                do { try process.run() } catch {
                    results[location] = CleanupScan(message: error.localizedDescription)
                    continue
                }
                scanProcess = process
                let result = await Task.detached(priority: .utility) {
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else {
                        return CleanupScan(message: "Mole stopped with status \(process.terminationStatus). Try scanning this folder again.")
                    }
                    return CleanupScan.read(data, area: location)
                }.value
                guard scanProcess === process else { return }
                results[location] = result
                scanProcess = nil
            }
            current = nil
            busy = false
        }
    }

    var scanning: Bool { scanProcess != nil }

    func trash(_ confirmed: [CleanupItem]) {
        guard !busy, !confirmed.isEmpty, confirmed == choices, confirmed.allSatisfy({ $0.area == area }) else { return }
        busy = true
        Task {
            let moved = await Task.detached(priority: .utility) {
                confirmed.filter { item in
                    guard CleanupItem.inspect(item.url, size: item.size, area: item.area) == item else { return false }
                    do {
                        try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                        return true
                    } catch { return false }
                }
            }.value
            results[area]?.items.removeAll { confirmed.contains($0) }
            selected.removeAll()
            let skipped = confirmed.count - moved.count
            notice = "Moved \(moved.count) to Trash." + (skipped > 0 ? " Skipped \(skipped) changed or inaccessible items. Scan again to review." : " Restore with Put Back in Finder.")
            busy = false
        }
    }
}

struct MolePreview: Sendable {
    static func modified(_ url: URL) -> Date? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        return attributes[.modificationDate] as? Date
    }

    static func updated(at url: URL, since previous: Date?) -> Self? {
        guard let date = modified(url), date != previous,
              let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return Self(String(decoding: data, as: UTF8.self))
    }

    struct Group: Sendable {
        let name: String
        var lines: [String] = []
    }
    var groups: [Group] = []
    var potential: String?
    init(_ text: String) {
        for part in text.split(separator: "\n") {
            let line = String(part)
            if line.hasPrefix("# Potential cleanup: ") {
                potential = String(line.dropFirst("# Potential cleanup: ".count))
            } else if line.hasPrefix("=== "), line.hasSuffix(" ==="), line.count > 8 {
                groups.append(Group(name: String(line.dropFirst(4).dropLast(4))))
            } else if !groups.isEmpty, !line.hasPrefix("#"), line.contains("  # ") {
                groups[groups.count - 1].lines.append(line)
            }
        }
        groups.removeAll { $0.lines.isEmpty }
    }
}
