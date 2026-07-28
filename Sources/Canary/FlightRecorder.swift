import Foundation

/// Appends every sample to a daily JSONL file under
/// ~/Library/Application Support/Canary/. Keeps 7 days.
final class FlightRecorder {
    let dir: URL
    var reportsDir: URL { dir.appendingPathComponent("reports") }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
    private let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("Canary", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: reportsDir, withIntermediateDirectories: true)
        prune()
    }

    private func fileURL(for date: Date) -> URL {
        dir.appendingPathComponent("flight-\(dayFmt.string(from: date)).jsonl")
    }

    func append(_ s: Sample) {
        guard var line = try? encoder.encode(s) else { return }
        line.append(0x0A)
        let url = fileURL(for: s.time)
        if let fh = try? FileHandle(forWritingTo: url) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }

    func samples(from: Date, to: Date) -> [Sample] {
        var out: [Sample] = []
        var day = Calendar.current.startOfDay(for: from)
        while day <= to {
            if let text = try? String(contentsOf: fileURL(for: day), encoding: .utf8) {
                for ln in text.split(separator: "\n") {
                    if let s = try? decoder.decode(Sample.self, from: Data(ln.utf8)),
                       s.time >= from, s.time <= to {
                        out.append(s)
                    }
                }
            }
            day = day.addingTimeInterval(86_400)
        }
        return out.sorted { $0.time < $1.time }
    }

    func prune(keepDays: Int = 7) {
        let cutoff = Date().addingTimeInterval(-Double(keepDays) * 86_400)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for n in names where n.hasPrefix("flight-") && n.hasSuffix(".jsonl") {
            let stamp = String(n.dropFirst("flight-".count).dropLast(".jsonl".count))
            if let d = dayFmt.date(from: stamp), d < cutoff {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(n))
            }
        }
    }
}
