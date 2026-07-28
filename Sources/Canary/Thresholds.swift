import Foundation

enum Level: Int, Comparable {
    case ok = 0, warn = 1, crit = 2

    static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .ok: return "Nominal"
        case .warn: return "Elevated"
        case .crit: return "Critical"
        }
    }
}

struct MetricStatus {
    let name: String
    let value: String
    let level: Level
    /// Core metrics (pressure, swap, compressor, disk) can drive the overall
    /// state to Critical on their own; supporting indicators (CPU-style
    /// metrics) cap the overall state at Elevated no matter how red they get.
    var core: Bool = true
}

/// Threshold defaults are calibrated against the 2026-07-29 watchdog panic:
/// 13 swapfiles + LOW swap space, compressor at 40%/69% of limits, mds wedged
/// in encrypted APFS I/O on a 24 GB machine.
struct Thresholds {
    static let standard = Thresholds()

    var swapWarnGB = 6.0, swapCritGB = 10.0
    var filesWarn = 8, filesCrit = 12
    var diskWarnGB = 40.0, diskCritGB = 20.0
    var writeWarnMBs = 400.0, writeCritMBs = 900.0
    var mdsWarn = 150.0, mdsCrit = 300.0
    var ktWarn = 250.0, ktCrit = 450.0
    var compressorWarnFrac = 0.45, compressorCritFrac = 0.60

    func evaluate(_ s: Sample) -> [MetricStatus] {
        var out: [MetricStatus] = []

        let pLevel: Level = s.pressure >= 4 ? .crit : (s.pressure >= 2 ? .warn : .ok)
        out.append(MetricStatus(name: "Memory pressure", value: pressureName(s.pressure), level: pLevel))

        let swapLevel: Level =
            (s.swapUsedGB >= swapCritGB || s.swapFiles >= filesCrit) ? .crit :
            (s.swapUsedGB >= swapWarnGB || s.swapFiles >= filesWarn) ? .warn : .ok
        out.append(MetricStatus(
            name: "Swap",
            value: String(format: "%.1f GB · %d files", s.swapUsedGB, s.swapFiles),
            level: swapLevel))

        let ram = Sampler.ramGB
        let compLevel: Level =
            s.compressorGB > ram * compressorCritFrac ? .crit :
            s.compressorGB > ram * compressorWarnFrac ? .warn : .ok
        out.append(MetricStatus(
            name: "Compressor",
            value: String(format: "%.1f GB of %.0f GB RAM", s.compressorGB, ram),
            level: compLevel))

        out.append(MetricStatus(
            name: "Free RAM",
            value: String(format: "%.1f GB", s.memFreeGB),
            level: .ok,
            core: false))

        let diskLevel: Level =
            s.diskFreeGB < diskCritGB ? .crit : (s.diskFreeGB < diskWarnGB ? .warn : .ok)
        out.append(MetricStatus(
            name: "Disk free",
            value: String(format: "%.0f GB", s.diskFreeGB),
            level: diskLevel))

        let writeLevel: Level =
            s.writeMBs > writeCritMBs ? .crit : (s.writeMBs > writeWarnMBs ? .warn : .ok)
        out.append(MetricStatus(
            name: "Disk I/O",
            value: String(format: "R %.0f · W %.0f MB/s", s.readMBs, s.writeMBs),
            level: writeLevel))

        let mdsLevel: Level =
            s.mdsCPU > mdsCrit ? .crit : (s.mdsCPU > mdsWarn ? .warn : .ok)
        out.append(MetricStatus(
            name: "Spotlight (mds)",
            value: String(format: "%.0f %%", s.mdsCPU),
            level: mdsLevel,
            core: false))

        let ktLevel: Level =
            s.kernelTaskCPU > ktCrit ? .crit : (s.kernelTaskCPU > ktWarn ? .warn : .ok)
        out.append(MetricStatus(
            name: "kernel_task",
            value: String(format: "%.0f %%", s.kernelTaskCPU),
            level: ktLevel,
            core: false))

        out.append(MetricStatus(
            name: "System CPU",
            value: String(format: "%.0f %%", s.sysCPU),
            level: .ok,
            core: false))

        return out
    }

    /// The composite signature that preceded the watchdog panic: sustained
    /// memory pressure + heavy swap + a saturated disk path.
    func prePanic(_ s: Sample) -> Bool {
        s.pressure >= 2 && s.swapUsedGB >= swapWarnGB &&
            (s.writeMBs > 200 || s.swapFiles >= filesWarn || s.mdsCPU > 100)
    }
}
