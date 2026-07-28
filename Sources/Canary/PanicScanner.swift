import Foundation

struct PanicEvent {
    let path: String
    let date: Date
    let name: String
}

/// Watches /Library/Logs/DiagnosticReports for new kernel-panic files and
/// builds a "what the system looked like before it died" report from the
/// flight recorder.
final class PanicScanner {
    private static let dirs = [
        "/Library/Logs/DiagnosticReports",
        "/Library/Logs/DiagnosticReports/Retired",
    ]
    private static let seenKey = "canary.lastPanicSeen"

    func scan() -> [PanicEvent] {
        var out: [PanicEvent] = []
        for dir in Self.dirs {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
            for n in names where n.lowercased().contains("panic") && !n.hasPrefix(".") {
                let p = dir + "/" + n
                let attrs = try? FileManager.default.attributesOfItem(atPath: p)
                let mtime = attrs?[.modificationDate] as? Date ?? .distantPast
                out.append(PanicEvent(path: p, date: mtime, name: n))
            }
        }
        return out.sorted { $0.date < $1.date }
    }

    /// Panics newer than the last acknowledged one. On first launch the
    /// baseline is 7 days back, so a recent panic (like the one that
    /// motivated this app) produces a report immediately.
    func newEvents() -> [PanicEvent] {
        let defaults = UserDefaults.standard
        var lastSeen = defaults.double(forKey: Self.seenKey)
        if lastSeen == 0 {
            lastSeen = Date().addingTimeInterval(-7 * 86_400).timeIntervalSince1970
            defaults.set(lastSeen, forKey: Self.seenKey)
        }
        return scan().filter { $0.date.timeIntervalSince1970 > lastSeen }
    }

    func markSeen(_ e: PanicEvent) {
        let defaults = UserDefaults.standard
        let stored = defaults.double(forKey: Self.seenKey)
        defaults.set(max(stored, e.date.timeIntervalSince1970), forKey: Self.seenKey)
    }

    func report(for e: PanicEvent, recorder: FlightRecorder) -> String {
        let windowStart = e.date.addingTimeInterval(-3600)
        let samples = recorder.samples(from: windowStart, to: e.date)

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"

        let text = Reporter.render(
            samples: samples,
            title: "CANARY — PRE-PANIC FLIGHT REPORT",
            subtitle: "Panic file: \(e.name)\nPanic time: \(fmt.string(from: e.date))  ·  window: 60 min before")

        let nameFmt = DateFormatter()
        nameFmt.locale = Locale(identifier: "en_US_POSIX")
        nameFmt.dateFormat = "yyyyMMdd-HHmm"
        let url = recorder.reportsDir.appendingPathComponent("panic-\(nameFmt.string(from: e.date)).txt")
        try? text.write(to: url, atomically: true, encoding: .utf8)
        return text + "\nSaved to: \(url.path)\n"
    }
}
