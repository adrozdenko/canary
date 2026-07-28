import Foundation

/// Renders a plain-text summary of a window of flight-recorder samples —
/// used both for post-panic reports and the on-demand "last hour" view.
enum Reporter {
    static func render(samples: [Sample], title: String, subtitle: String) -> String {
        var out = ""
        out += "\(title)\n"
        out += String(repeating: "=", count: title.count) + "\n"
        out += "\(subtitle)\n\n"

        guard !samples.isEmpty else {
            out += "No flight data recorded for this window.\n"
            out += "(Canary logs a sample every 30 s while it is running — data collection\n"
            out += "is active from now on, so the next report will have the full picture.)\n"
            return out
        }

        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        timeFmt.dateFormat = "HH:mm:ss"

        out += "Samples    : \(samples.count)\n"
        out += "From       : \(timeFmt.string(from: samples.first!.time))\n"
        out += "To         : \(timeFmt.string(from: samples.last!.time))\n\n"

        func row(_ name: String, _ values: [Double], unit: String, decimals: Int = 1) -> String {
            guard let first = values.first, let lastV = values.last,
                  let mx = values.max() else { return "" }
            let avg = values.reduce(0, +) / Double(values.count)
            let f = "%.\(decimals)f"
            return String(
                format: "  %-16s \(f) → \(f) %@   (avg \(f), peak \(f))\n",
                (name as NSString).utf8String!, first, lastV, unit, avg, mx)
        }

        out += "METRICS (first → last of window)\n"
        out += row("Swap used", samples.map(\.swapUsedGB), unit: "GB")
        out += row("Swap files", samples.map { Double($0.swapFiles) }, unit: "", decimals: 0)
        out += row("Compressor", samples.map(\.compressorGB), unit: "GB")
        out += row("Free RAM", samples.map(\.memFreeGB), unit: "GB")
        out += row("Disk free", samples.map(\.diskFreeGB), unit: "GB", decimals: 0)
        out += row("Disk write", samples.map(\.writeMBs), unit: "MB/s", decimals: 0)
        out += row("Disk read", samples.map(\.readMBs), unit: "MB/s", decimals: 0)
        out += row("Spotlight CPU", samples.map(\.mdsCPU), unit: "%", decimals: 0)
        out += row("kernel_task", samples.map(\.kernelTaskCPU), unit: "%", decimals: 0)
        out += row("System CPU", samples.map(\.sysCPU), unit: "%", decimals: 0)

        out += "\nMEMORY-PRESSURE TIMELINE\n"
        var prev = -1
        var transitions = 0
        for s in samples where s.pressure != prev {
            out += "  \(timeFmt.string(from: s.time))  \(pressureName(s.pressure))\n"
            prev = s.pressure
            transitions += 1
        }
        if transitions == 1 {
            out += "  (no changes during the window)\n"
        }

        let th = Thresholds.standard
        let flagged = samples.filter { th.prePanic($0) }
        if let firstFlag = flagged.first {
            out += "\n⚠ PRE-PANIC PATTERN was active in \(flagged.count) of \(samples.count) samples,"
            out += " first at \(timeFmt.string(from: firstFlag.time)).\n"
        }
        return out
    }
}
