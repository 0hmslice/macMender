import AppKit
import Combine
import Foundation

@MainActor
final class AppCatalogService: ObservableObject {
    @Published private(set) var apps: [InstalledApp] = []
    @Published private(set) var recentAppPaths: [String] = []
    @Published private(set) var isScanning: Bool = false

    private var iconCache: [String: NSImage] = [:]
    private var scanTask: Task<Void, Never>?
    private var lastScanDate: Date?
    private var cancellables = Set<AnyCancellable>()

    private static let recentAppsKey = "macMender.launcher.recentAppPaths"
    private static let maxRecentApps = 24

    init() {
        self.recentAppPaths = UserDefaults.standard.stringArray(forKey: Self.recentAppsKey) ?? []
        observeAppActivations()
    }

    /// Instant in-memory update of running flags (microseconds, zero disk I/O).
    func updateRunningStatesInMemory() {
        let runningPaths = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path }
        )

        var changed = false
        var updated = apps
        for index in updated.indices {
            let resolvedPath = updated[index].url.resolvingSymlinksInPath().standardizedFileURL.path
            let isNowRunning = runningPaths.contains(resolvedPath) || runningPaths.contains(updated[index].id)
            if updated[index].isRunning != isNowRunning {
                updated[index].isRunning = isNowRunning
                changed = true
            }
        }
        if changed {
            apps = updated
        }
    }

    /// Scans disk only when the catalog is empty or stale so opening the launcher stays instant.
    func refreshIfNeeded(maxAge: TimeInterval = 300) {
        if apps.isEmpty {
            refresh()
            return
        }
        if let lastScanDate, Date().timeIntervalSince(lastScanDate) < maxAge {
            return
        }
        refresh()
    }

    func refresh() {
        scanTask?.cancel()
        isScanning = true

        let runningAppsSnapshot: [(url: URL, name: String, bundleID: String?)] = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let url = app.bundleURL else { return nil }
                return (url, app.localizedName ?? url.deletingPathExtension().lastPathComponent, app.bundleIdentifier)
            }
        let runningPaths = Set(runningAppsSnapshot.map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })

        scanTask = Task { [weak self] in
            let discovered = await Task.detached(priority: .userInitiated) {
                Self.scanInstalledApplications(
                    runningApps: runningAppsSnapshot,
                    runningPaths: runningPaths
                )
            }.value
            guard !Task.isCancelled, let self else { return }
            self.apps = discovered
            self.lastScanDate = Date()
            self.isScanning = false
            self.prewarmTopIcons()
        }
    }

    func recordAppActivation(at url: URL) {
        let path = url.standardizedFileURL.path
        if recentAppPaths.first == path { return }
        recentAppPaths.removeAll { $0 == path }
        recentAppPaths.insert(path, at: 0)
        if recentAppPaths.count > Self.maxRecentApps {
            recentAppPaths.removeLast(recentAppPaths.count - Self.maxRecentApps)
        }
        UserDefaults.standard.set(recentAppPaths, forKey: Self.recentAppsKey)
    }

    func icon(for app: InstalledApp) -> NSImage {
        if let cached = iconCache[app.id] {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: app.url.path)
        icon.size = NSSize(width: 28, height: 28)
        iconCache[app.id] = icon
        return icon
    }

    private func prewarmTopIcons() {
        let recentSet = Set(recentAppPaths.prefix(10))
        let topApps = apps.filter { $0.isRunning || recentSet.contains($0.id) }.prefix(14)
        for app in topApps where iconCache[app.id] == nil {
            let icon = NSWorkspace.shared.icon(forFile: app.url.path)
            icon.size = NSSize(width: 28, height: 28)
            iconCache[app.id] = icon
        }
    }

    private func observeAppActivations() {
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.activationPolicy == .regular,
                      let bundleURL = app.bundleURL else {
                    return
                }
                Task { @MainActor [weak self] in
                    self?.recordAppActivation(at: bundleURL)
                }
            }
            .store(in: &cancellables)
    }

    nonisolated static func defaultSearchDirectories(fileManager: FileManager = .default) -> [URL] {
        [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications", isDirectory: true),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
    }

    nonisolated static func scanInstalledApplications(
        directories: [URL]? = nil,
        runningApps: [(url: URL, name: String, bundleID: String?)] = [],
        runningPaths: Set<String> = [],
        fileManager: FileManager = .default
    ) -> [InstalledApp] {
        let roots = directories ?? defaultSearchDirectories(fileManager: fileManager)
        var seenPaths = Set<String>()
        var seenBundleIDs = Set<String>()
        var discovered: [InstalledApp] = []

        for root in roots {
            guard fileManager.fileExists(atPath: root.path) else { continue }
            collectApps(
                in: root,
                depth: 0,
                maxDepth: 3,
                fileManager: fileManager,
                runningPaths: runningPaths,
                seenPaths: &seenPaths,
                seenBundleIDs: &seenBundleIDs,
                into: &discovered
            )
        }

        let finderURL = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        if fileManager.fileExists(atPath: finderURL.path) {
            appendApp(
                at: finderURL,
                fileManager: fileManager,
                runningPaths: runningPaths,
                seenPaths: &seenPaths,
                seenBundleIDs: &seenBundleIDs,
                into: &discovered
            )
        }

        for running in runningApps {
            appendApp(
                at: running.url,
                fallbackName: running.name,
                fallbackBundleID: running.bundleID,
                fileManager: fileManager,
                runningPaths: runningPaths,
                seenPaths: &seenPaths,
                seenBundleIDs: &seenBundleIDs,
                into: &discovered
            )
        }

        discovered.sort {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        return discovered
    }

    nonisolated private static func collectApps(
        in directory: URL,
        depth: Int,
        maxDepth: Int,
        fileManager: FileManager,
        runningPaths: Set<String>,
        seenPaths: inout Set<String>,
        seenBundleIDs: inout Set<String>,
        into results: inout [InstalledApp]
    ) {
        guard depth <= maxDepth else { return }
        guard let entries = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for url in entries {
            if url.pathExtension.lowercased() == "app" {
                appendApp(
                    at: url,
                    fileManager: fileManager,
                    runningPaths: runningPaths,
                    seenPaths: &seenPaths,
                    seenBundleIDs: &seenBundleIDs,
                    into: &results
                )
            } else if depth < maxDepth {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if values?.isDirectory == true, values?.isPackage != true {
                    collectApps(
                        in: url,
                        depth: depth + 1,
                        maxDepth: maxDepth,
                        fileManager: fileManager,
                        runningPaths: runningPaths,
                        seenPaths: &seenPaths,
                        seenBundleIDs: &seenBundleIDs,
                        into: &results
                    )
                }
            }
        }
    }

    nonisolated private static func appendApp(
        at url: URL,
        fallbackName: String? = nil,
        fallbackBundleID: String? = nil,
        fileManager: FileManager,
        runningPaths: Set<String>,
        seenPaths: inout Set<String>,
        seenBundleIDs: inout Set<String>,
        into results: inout [InstalledApp]
    ) {
        let resolvedURL = url.resolvingSymlinksInPath().standardizedFileURL
        let standardizedPath = resolvedURL.path
        guard seenPaths.insert(standardizedPath).inserted else { return }

        let bundle = Bundle(url: resolvedURL)
        let bundleID = bundle?.bundleIdentifier ?? fallbackBundleID
        if let bundleID, !seenBundleIDs.insert(bundleID).inserted {
            return
        }

        let fileStem = url.deletingPathExtension().lastPathComponent
        let localizedDisplay = fileManager.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards, .caseInsensitive])
        let cfDisplay = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        let cfName = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String

        let primaryName = [localizedDisplay, cfDisplay, cfName, fallbackName, fileStem]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? fileStem

        let aliasSet = Set(
            [fileStem, localizedDisplay, cfDisplay, cfName, fallbackName]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.caseInsensitiveCompare(primaryName) != .orderedSame }
        )

        let isRunning = runningPaths.contains(standardizedPath) || runningPaths.contains(url.standardizedFileURL.path)

        results.append(InstalledApp(
            name: primaryName,
            url: url,
            bundleIdentifier: bundleID,
            aliases: Array(aliasSet),
            isRunning: isRunning
        ))
    }
}
