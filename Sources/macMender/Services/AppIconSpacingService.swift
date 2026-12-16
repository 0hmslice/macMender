import AppKit
import Combine
import Security

/// An app with an icon in the menu bar.
struct MenuBarApp: Identifiable, Equatable, Sendable {
    var bundleIdentifier: String
    var name: String
    var url: URL
    /// Sandboxed apps keep their settings in a protected container macMender must not write to.
    var isSandboxed: Bool
    /// The app's own spacing, or `nil` while it follows the overall setting.
    var spacing: Int?

    var id: String { bundleIdentifier }
}

/// Gives single apps their own menu bar icon spacing.
///
/// AppKit reads the spacing inside each app as it starts, looking at the app's own settings before
/// the ones every app shares. Writing the same keys there changes that app and nothing else.
@MainActor
final class AppIconSpacingService: ObservableObject {
    @Published private(set) var apps: [MenuBarApp] = []
    @Published private(set) var isScanning = false
    /// Apps whose new spacing takes effect once they are opened again.
    @Published private(set) var waitingToReopen: Set<String> = []
    @Published private(set) var reopening: Set<String> = []
    @Published private(set) var message: String?

    private var cancellables = Set<AnyCancellable>()

    init() {
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.waitingToReopen.remove($0) }
            .store(in: &cancellables)
    }

    func refresh() async {
        guard !isScanning else { return }
        isScanning = true
        apps = await Self.findApps()
        isScanning = false
    }

    func setSpacing(_ spacing: Int?, for app: MenuBarApp) {
        guard !app.isSandboxed else { return }
        guard Self.writeSpacing(spacing, for: app.bundleIdentifier) else {
            message = "macOS did not save the spacing for \(app.name)."
            return
        }
        message = nil
        if let index = apps.firstIndex(where: { $0.id == app.id }) { apps[index].spacing = spacing }
        waitingToReopen.insert(app.id)
    }

    /// Asks the app to quit, as its own Quit command would, then opens it again.
    func reopen(_ app: MenuBarApp) async {
        guard reopening.insert(app.id).inserted else { return }
        defer { reopening.remove(app.id) }
        message = nil

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleIdentifier)
        running.forEach { $0.terminate() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(8))
        while running.contains(where: { !$0.isTerminated }) {
            guard ContinuousClock.now < deadline else {
                message = "\(app.name) is still open. It may be asking you to save something."
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        do {
            try await NSWorkspace.shared.openApplication(at: app.url, configuration: configuration)
            waitingToReopen.remove(app.id)
        } catch {
            message = "\(app.name) could not be opened again: \(error.localizedDescription)"
        }
    }

    // MARK: Finding apps

    private nonisolated static func findApps() async -> [MenuBarApp] {
        let candidates = await MainActor.run {
            NSWorkspace.shared.runningApplications.compactMap { app -> (pid_t, MenuBarApp)? in
                guard let identifier = app.bundleIdentifier, let url = app.bundleURL, isAdjustable(identifier) else { return nil }
                return (app.processIdentifier, MenuBarApp(
                    bundleIdentifier: identifier, name: app.localizedName ?? identifier, url: url, isSandboxed: false
                ))
            }
        }
        // Asking every app takes a moment when one is slow to answer, so it happens in parallel.
        let found = await withTaskGroup(of: MenuBarApp?.self) { group in
            for (processIdentifier, app) in candidates {
                group.addTask {
                    guard hasMenuBarIcon(processIdentifier) else { return nil }
                    var app = app
                    app.isSandboxed = isSandboxed(app.url)
                    app.spacing = app.isSandboxed ? nil : readSpacing(for: app.bundleIdentifier)
                    return app
                }
            }
            return await group.reduce(into: [String: MenuBarApp]()) { apps, app in
                if let app { apps[app.id] = app }
            }
        }
        return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// macMender sizes its own icon, and Apple's apps are protected.
    nonisolated static func isAdjustable(_ bundleIdentifier: String) -> Bool {
        bundleIdentifier != AppIdentity.bundleIdentifier && !bundleIdentifier.hasPrefix("com.apple.")
    }

    private nonisolated static func hasMenuBarIcon(_ processIdentifier: pid_t) -> Bool {
        let application = AXUIElementCreateApplication(processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.5)
        var extras: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXExtrasMenuBarAttribute as CFString, &extras) == .success,
              let extras, CFGetTypeID(extras) == AXUIElementGetTypeID() else { return false }
        var count: CFIndex = 0
        return AXUIElementGetAttributeValueCount(extras as! AXUIElement, kAXChildrenAttribute as CFString, &count) == .success && count > 0
    }

    nonisolated static func isSandboxed(_ url: URL) -> Bool {
        var code: SecStaticCode?
        var information: CFDictionary?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSRequirementInformation), &information) == errSecSuccess,
              let entitlements = (information as? [String: Any])?[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        else { return false }
        return entitlements["com.apple.security.app-sandbox"] as? Bool == true
    }

    // MARK: Settings

    nonisolated static func readSpacing(for bundleIdentifier: String) -> Int? {
        CFPreferencesSynchronize(bundleIdentifier as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return (CFPreferencesCopyValue(
            MenuBarSpacingDefaultsPlan.keys[0] as CFString, bundleIdentifier as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        ) as? NSNumber)?.intValue
    }

    /// Returns whether the value reads back as written.
    nonisolated static func writeSpacing(_ spacing: Int?, for bundleIdentifier: String) -> Bool {
        let plan = MenuBarSpacingDefaultsPlan(
            preference: .custom,
            operation: spacing.map { .write(MenuBarSpacingPreference.clampedValue($0)) } ?? .delete
        )
        for key in MenuBarSpacingDefaultsPlan.keys {
            let value: CFNumber? = switch plan.operation(for: key) {
            case .write(let number): number as CFNumber
            case .delete: nil
            }
            CFPreferencesSetValue(key as CFString, value, bundleIdentifier as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }
        return CFPreferencesSynchronize(bundleIdentifier as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            && readSpacing(for: bundleIdentifier) == spacing.map(MenuBarSpacingPreference.clampedValue)
    }
}
