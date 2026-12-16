import Foundation

/// Runs Apple's `system_profiler`, which answers without the permission prompts that the
/// equivalent frameworks show.
enum SystemProfiler {
    /// Takes a moment, so call it only for something that is on screen.
    static func read(_ dataType: String) -> Data? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["-json", dataType]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }
}
