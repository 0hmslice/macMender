import AppKit
import Combine
import CoreAudio

/// An app that is making sound, and how loud it plays compared with everything else.
struct AppVolume: Equatable, Identifiable {
    /// The app's bundle identifier.
    var id: String
    var name: String
    var icon: NSImage?
    /// 0 to 1, where 1 leaves the app alone.
    var volume: Double
}

/// Gives every app that makes sound its own volume, under the Mac's.
///
/// An app at full volume is left entirely alone. Only apps that were turned down are tapped, and
/// nothing listens or runs when there are none and the panel is closed.
@MainActor
final class AppVolumeMixer: ObservableObject {
    @Published private(set) var apps: [AppVolume] = []
    @Published private(set) var permission = SystemAudioPermission.Status.notDetermined

    private struct PlayingApp {
        var name: String
        var icon: NSImage?
        var processes: [AudioObjectID] = []
        var isPlaying = false
    }

    private static let defaultsKey = "AppVolumes"
    /// Every app that is not at full volume, remembered between launches.
    private var volumes: [String: Double] = [:]
    private var taps: [String: any AppVolumeControlling] = [:]
    private var systemListeners: [AudioObjectListener] = []
    private var processListeners: [AudioObjectID: AudioObjectListener] = [:]
    private var outputUID: String?
    private var isShown = false
    private var isUpdateScheduled = false
    /// Apps stay listed while the panel is open, so one that pauses does not vanish from under the pointer.
    private var listedApps: Set<String> = []

    static var isSupported: Bool {
        if #available(macOS 14.2, *) { true } else { false }
    }

    /// Off, every app returns to normal, but its volume is remembered.
    func setEnabled(_ isEnabled: Bool) {
        let saved = isEnabled ? UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: Double] ?? [:] : [:]
        guard saved != volumes else { return }
        volumes = saved
        update()
    }

    func setShown(_ isShown: Bool) {
        self.isShown = isShown
        listedApps = []
        update()
    }

    func setVolume(_ volume: Double, for id: String) {
        guard permission == .granted else { return }
        // The last few points of the slider mean "leave it alone".
        volumes[id] = volume > 0.98 ? nil : max(0, volume)
        if let volume = volumes[id] { taps[id]?.setVolume(volume) }
        if (taps[id] == nil) != (volumes[id] == nil) { update() } else { publishVolumes() }
        UserDefaults.standard.set(volumes, forKey: Self.defaultsKey)
    }

    func askForPermission() {
        if permission == .denied {
            NSWorkspace.shared.open(SystemAudioPermission.settingsURL)
            return
        }
        Task {
            _ = await SystemAudioPermission.ask()
            update()
        }
    }

    // MARK: Following the apps that play

    private func scheduleUpdate() {
        guard !isUpdateScheduled else { return }
        isUpdateScheduled = true
        // Starting to play changes several properties at once.
        Task {
            isUpdateScheduled = false
            update()
        }
    }

    private func update() {
        guard Self.isSupported, isShown || !volumes.isEmpty else {
            stop()
            return
        }
        permission = SystemAudioPermission.status
        let apps = playingApps()
        listen()
        updateTaps(for: apps)
        if isShown { publish(apps) }
    }

    private func stop() {
        taps.values.forEach { $0.stop() }
        taps = [:]
        (systemListeners + Array(processListeners.values)).forEach { $0.stop() }
        systemListeners = []
        processListeners = [:]
        if !apps.isEmpty { apps = [] }
    }

    private func listen() {
        if systemListeners.isEmpty {
            systemListeners = [.processes, .defaultOutput].compactMap { address in
                AudioObjectListener(.system, address) { [weak self] in self?.scheduleUpdate() }
            }
        }
        let processes = Set(AudioObjectID.system.objects(.processes))
        for (process, listener) in processListeners where !processes.contains(process) {
            listener.stop()
            processListeners[process] = nil
        }
        for process in processes where processListeners[process] == nil {
            processListeners[process] = AudioObjectListener(process, .init(kAudioProcessPropertyIsRunningOutput)) { [weak self] in
                self?.scheduleUpdate()
            }
        }
    }

    /// Groups Core Audio's processes by app, since browsers and many others play from helpers.
    private func playingApps() -> [String: PlayingApp] {
        var apps: [String: PlayingApp] = [:]
        for process in AudioObjectID.system.objects(.processes) {
            guard let pid = process.value(.init(kAudioProcessPropertyPID), as: pid_t.self),
                  let app = ResponsibleApp.find(for: pid), app.processIdentifier != getpid(), isApp(app),
                  let id = app.bundleIdentifier else { continue }
            var entry = apps[id] ?? PlayingApp(name: app.localizedName ?? id, icon: app.icon)
            entry.processes.append(process)
            entry.isPlaying = entry.isPlaying || process.flag(.init(kAudioProcessPropertyIsRunningOutput)) == true
            apps[id] = entry
        }
        return apps
    }

    /// Control Center and other parts of macOS also play sounds, but nobody thinks of them as apps.
    private func isApp(_ app: NSRunningApplication) -> Bool {
        app.activationPolicy == .regular || app.bundleIdentifier?.hasPrefix("com.apple.") != true
    }

    private func updateTaps(for apps: [String: PlayingApp]) {
        guard #available(macOS 14.2, *) else { return }
        let uid = AudioObjectID.defaultOutput?.string(.deviceUID)
        let outputChanged = uid != outputUID
        outputUID = uid
        for (id, tap) in taps where outputChanged || volumes[id] == nil || apps[id] == nil || permission != .granted {
            tap.stop()
            taps[id] = nil
        }
        guard permission == .granted, let uid else { return }
        for (id, volume) in volumes {
            guard let app = apps[id] else { continue }
            if taps[id] == nil { taps[id] = AppVolumeTap(processes: app.processes, outputUID: uid, volume: volume) }
            taps[id]?.setProcesses(app.processes)
            taps[id]?.setPlaying(app.isPlaying)
        }
    }

    private func publish(_ apps: [String: PlayingApp]) {
        listedApps.formUnion(apps.filter { $0.value.isPlaying || volumes[$0.key] != nil }.keys)
        let listed = apps
            .filter { listedApps.contains($0.key) }
            .map { AppVolume(id: $0.key, name: $0.value.name, icon: $0.value.icon, volume: volumes[$0.key] ?? 1) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if listed != self.apps { self.apps = listed }
    }

    private func publishVolumes() {
        for index in apps.indices { apps[index].volume = volumes[apps[index].id] ?? 1 }
    }
}

/// The part of `AppVolumeTap` the mixer uses, so it can be stored on every version of macOS.
@MainActor
protocol AppVolumeControlling {
    func setVolume(_ volume: Double)
    func setProcesses(_ processes: [AudioObjectID])
    func setPlaying(_ shouldPlay: Bool)
    func stop()
}

@available(macOS 14.2, *)
extension AppVolumeTap: AppVolumeControlling {}

/// Finds the app a helper process belongs to, the way macOS attributes its permissions.
private enum ResponsibleApp {
    private static let responsiblePID = PrivateSymbol.resolve(
        "responsibility_get_pid_responsible_for_pid", framework: "TCC", as: (@convention(c) (pid_t) -> pid_t).self
    )

    static func find(for pid: pid_t) -> NSRunningApplication? {
        responsiblePID.flatMap { NSRunningApplication(processIdentifier: $0(pid)) } ?? NSRunningApplication(processIdentifier: pid)
    }
}
