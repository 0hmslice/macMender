import Foundation
import UserNotifications

struct StatsAlertGate {
    private var start: [Reading: Date] = [:]
    private var active: Set<Reading> = []

    mutating func evaluate(_ key: Reading, value: Double?, limit: Double?, at now: Date) -> Bool {
        guard let limit, let value else {
            start[key] = nil
            active.remove(key)
            return false
        }
        let delta = key == .battery ? limit - value : value - limit
        guard delta >= 0 else {
            start[key] = nil
            if delta <= -3 { active.remove(key) }
            return false
        }
        if start[key] == nil { start[key] = now }
        guard now.timeIntervalSince(start[key] ?? now) >= 15 else { return false }
        return active.insert(key).inserted
    }
}

extension MacStats {
    func enableAlert(_ key: Reading) async {
        do {
            guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                alertError = "Allow macMender notifications in System Settings to enable alerts."
                return
            }
            alertError = nil
            layout.alerts = (layout.alerts ?? [:]).merging([key.id: key == .battery ? 20 : 90]) { a, _ in a }
        } catch { alertError = error.localizedDescription }
    }

    func checkAlerts(_ sample: MacSample) {
        let now = Date()
        for key in Reading.allCases {
            let value = key == .temperature ? sample.thermal?.cpu_temp : sample.value(key)
            guard gate.evaluate(key, value: value, limit: layout.alerts?[key.id], at: now) else { continue }
            let note = UNMutableNotificationContent()
            note.title = key == .battery ? "Low battery" : "High \(key == .temperature ? "CPU temperature" : key.rawValue)"
            let reading = key == .temperature ? sample.degrees(value ?? 0) : sample.summary(key)
            note.body = "\(reading) for at least 15 seconds"
            note.sound = .default
            let request = UNNotificationRequest(identifier: "stats." + key.id, content: note, trigger: nil)
            UNUserNotificationCenter.current().add(request) { _ in }
        }
    }
}
