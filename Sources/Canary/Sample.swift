import Foundation

/// One flight-recorder data point. Field set mirrors the evidence visible in a
/// watchdog-panic log: swap state, compressor, memory pressure, disk headroom,
/// disk throughput, and the CPU of the usual I/O suspects.
struct Sample: Codable {
    var time: Date
    var pressure: Int        // kern.memorystatus_vm_pressure_level: 1 normal, 2 warning, 4 critical
    var swapUsedGB: Double
    var swapTotalGB: Double
    var swapFiles: Int
    var compressorGB: Double
    var memFreeGB: Double
    var diskFreeGB: Double
    var readMBs: Double
    var writeMBs: Double
    var mdsCPU: Double       // mds + mds_stores + mdworker* combined %CPU
    var kernelTaskCPU: Double
    var sysCPU: Double       // system-wide busy %
}

func pressureName(_ level: Int) -> String {
    switch level {
    case 1: return "Normal"
    case 2: return "Warning"
    case 4: return "Critical"
    default: return "Level \(level)"
    }
}
