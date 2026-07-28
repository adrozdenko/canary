import Foundation
import UserNotifications

/// Sends macOS notifications with per-metric cooldowns. Escalations
/// (ok→warn, warn→crit) always fire; a metric stuck at the same elevated
/// level re-fires only after the cooldown.
final class Alerter {
    static var isBundled: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app")
    }

    private var last: [String: (level: Level, at: Date)] = [:]
    private let cooldown: TimeInterval = 1800

    func process(statuses: [MetricStatus], prePanic: Bool, overall: Level) {
        for st in statuses {
            consider(key: st.name, level: st.level,
                     title: st.level == .crit ? "Canary 🔴 \(st.name)" : "Canary ⚠️ \(st.name)",
                     body: "\(st.name): \(st.value)",
                     critical: st.level == .crit)
        }
        if prePanic {
            consider(key: "pre-panic",
                     level: .crit,
                     title: "Canary 🔴 Pre-panic pattern",
                     body: "Memory pressure + heavy swap + disk churn — the classic prelude to a watchdog kernel panic. Save your work; close heavy apps or reboot soon.",
                     critical: true)
        }
        // One "all clear" when the system recovers from an elevated state.
        let prevOverall = last["overall"]?.level ?? .ok
        if overall == .ok, prevOverall > .ok {
            notify(title: "Canary ✅ Back to normal", body: "All monitored metrics are nominal again.", critical: false)
        }
        last["overall"] = (overall, last["overall"]?.at ?? Date())
    }

    private func consider(key: String, level: Level, title: String, body: String, critical: Bool) {
        let prev = last[key]
        if level == .ok {
            if prev != nil { last[key] = (.ok, prev!.at) }
            return
        }
        let escalated = prev == nil || level > prev!.level
        let cooledDown = prev == nil || Date().timeIntervalSince(prev!.at) > cooldown
        guard escalated || cooledDown else {
            last[key] = (level, prev!.at)
            return
        }
        last[key] = (level, Date())
        notify(title: title, body: body, critical: critical)
    }

    func notify(title: String, body: String, critical: Bool) {
        if Alerter.isBundled {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if critical { content.sound = .default }
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(req)
        } else {
            // Dev fallback when running the bare binary (no bundle → UN* unavailable).
            let esc = { (s: String) in s.replacingOccurrences(of: "\\", with: "\\\\")
                                        .replacingOccurrences(of: "\"", with: "\\\"") }
            let script = "display notification \"\(esc(body))\" with title \"\(esc(title))\""
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            try? p.run()
        }
    }
}
