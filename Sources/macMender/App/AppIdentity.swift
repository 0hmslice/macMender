import Foundation

enum AppIdentity {
    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "com.ryan.macMender"
    }

    static var isDevBuild: Bool {
        bundleIdentifier.hasSuffix(".dev")
    }

    static var displayName: String {
        if let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
           !displayName.isEmpty {
            return displayName
        }
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String,
           !name.isEmpty {
            return name
        }
        return isDevBuild ? "macMender Dev" : "macMender"
    }

    static var supportFolderName: String {
        isDevBuild ? "macMender-Dev" : "macMender"
    }

    static var statusItemAutosaveName: String {
        isDevBuild ? "macMenderDev.StatusItem" : "macMender.StatusItem"
    }

    /// macOS 27.3 replaced the Accessibility toggle list for window/input utilities with
    /// "System & App Protection Override" (+ -> Recently Requested -> Bypass System Protections).
    static var usesProtectionOverrideUI: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.majorVersion > 27 || (v.majorVersion == 27 && v.minorVersion >= 3)
    }

    static var accessibilityPermissionTitle: String {
        usesProtectionOverrideUI ? "System & App Protection Override" : "Accessibility"
    }
}
