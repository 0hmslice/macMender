import Foundation

/// The "System Audio Recording" permission that macOS requires before one app may touch another
/// app's sound. Without it Core Audio hands over silence, so macMender checks first.
enum SystemAudioPermission {
    enum Status { case granted, denied, notDetermined }

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    private static var service: CFString { "kTCCServiceAudioCapture" as CFString }
    private static let preflight = PrivateSymbol.resolve("TCCAccessPreflight", framework: "TCC", as: Preflight.self)
    private static let request = PrivateSymbol.resolve("TCCAccessRequest", framework: "TCC", as: Request.self)

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!

    static var status: Status {
        switch preflight?(service, nil) {
        case 0: .granted
        case 1: .denied
        default: .notDetermined
        }
    }

    static func ask() async -> Bool {
        guard let request else { return false }
        return await withCheckedContinuation { continuation in
            request(service, nil) { continuation.resume(returning: $0) }
        }
    }
}
