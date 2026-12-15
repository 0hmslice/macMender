import AppKit
import Foundation

@MainActor
final class AppCatalogService: ObservableObject {
    @Published private(set) var apps: [InstalledApp] = []
    @Published private(set) var isScanning: Bool = false

    private var iconCache: [String: NSImage] = [:]
    private var scanTask: Task<Void, Never>?

    func refresh() {
        scanTask?.cancel()
        isScanning = true

        let runningAppsSnapshot: [(url: URL, name: String, bundleID: String?)] = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let url = app.bundleURL else { return nil }
                return (url, app.localizedName ?? url.deletingPathExtension().lastPathComponent, app.bundleIdentifier)
            }
        let runningPaths = Set(runningAppsSnapshot.map { $0.url.standardizedFileURL.path })

        scanTask = Task { [weak self] in
            let discovered = await Task.detached(priority: .userInitiated) {
                Self.scanInstalledApplications(
                    runningApps: runningAppsSnapshot,
                    runningPaths: runningPaths
                )
            }.value
            guard !Task.isCancelled, let self else { return }
            self.apps = discovered
            self.isScanning = false
        }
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

        // Always include Finder.app from CoreServices if present.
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

        // Include any currently running GUI apps installed outside standard directories.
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
