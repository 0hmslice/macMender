import AppKit

/// Finds out which of Apple's own status icons are still in the menu bar.
///
/// macOS has no public way to hide them, so macMender only looks and points to System Settings.
enum AppleMenuBarIcons {
    static var domain: CFString { "com.apple.controlcenter" as CFString }
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!

    static func visible(among modules: [StatusModule]) -> [StatusModule] {
        CFPreferencesAppSynchronize(domain)
        return modules.filter {
            (CFPreferencesCopyAppValue($0.appleVisibilityKey as CFString, domain) as? NSNumber)?.boolValue == true
        }
    }
}
