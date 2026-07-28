import Foundation
import Darwin
import IOKit

/// Collects one Sample. Rate metrics (disk MB/s, system CPU %) are deltas
/// against the previous call, so the first sample reports 0 for those.
final class Sampler {
    private var prevDisk: (read: UInt64, write: UInt64, at: Date)?
    private var prevTicks: (busy: UInt64, total: UInt64)?

    static let ramGB: Double = {
        var v: UInt64 = 0
        var size = MemoryLayout<UInt64>.stride
        sysctlbyname("hw.memsize", &v, &size, nil, 0)
        return Double(v) / 1_073_741_824
    }()

    func sample() -> Sample {
        let now = Date()
        let swap = swapUsage()
        let vm = vmStats()
        let disk = diskCounters()

        var readMBs = 0.0, writeMBs = 0.0
        if let p = prevDisk {
            let dt = now.timeIntervalSince(p.at)
            if dt > 0.5 {
                readMBs = Double(disk.read &- p.read) / dt / 1_048_576
                writeMBs = Double(disk.write &- p.write) / dt / 1_048_576
            }
        }
        prevDisk = (disk.read, disk.write, now)

        let ticks = cpuTicks()
        var sysCPU = 0.0
        if let p = prevTicks, ticks.total > p.total {
            sysCPU = Double(ticks.busy &- p.busy) / Double(ticks.total &- p.total) * 100
        }
        prevTicks = ticks

        return Sample(
            time: now,
            pressure: pressureLevel(),
            swapUsedGB: swap.usedGB,
            swapTotalGB: swap.totalGB,
            swapFiles: swapFileCount(),
            compressorGB: vm.compressorGB,
            memFreeGB: vm.freeGB,
            diskFreeGB: diskFreeGB(),
            readMBs: readMBs,
            writeMBs: writeMBs,
            mdsCPU: mdsCPU(),
            kernelTaskCPU: kernelTaskCPU(),
            sysCPU: sysCPU
        )
    }

    // MARK: - Individual probes

    private func swapUsage() -> (usedGB: Double, totalGB: Double) {
        var xsw = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        guard sysctlbyname("vm.swapusage", &xsw, &size, nil, 0) == 0 else { return (0, 0) }
        let gib = 1_073_741_824.0
        return (Double(xsw.xsu_used) / gib, Double(xsw.xsu_total) / gib)
    }

    private func pressureLevel() -> Int {
        var level: UInt32 = 1
        var size = MemoryLayout<UInt32>.stride
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        return Int(level)
    }

    private func swapFileCount() -> Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/private/var/vm")) ?? []
        return names.filter { $0.hasPrefix("swapfile") }.count
    }

    private func vmStats() -> (compressorGB: Double, freeGB: Double) {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, 0) }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let gib = 1_073_741_824.0
        return (
            Double(stats.compressor_page_count) * Double(pageSize) / gib,
            Double(stats.free_count) * Double(pageSize) / gib
        )
    }

    private func diskFreeGB() -> Double {
        let url = URL(fileURLWithPath: "/System/Volumes/Data")
        if let vals = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let cap = vals.volumeAvailableCapacityForImportantUsage, cap > 0 {
            return Double(cap) / 1e9
        }
        var st = statfs()
        if statfs("/System/Volumes/Data", &st) == 0 {
            return Double(st.f_bavail) * Double(st.f_bsize) / 1e9
        }
        return 0
    }

    /// Cumulative bytes moved by every IOBlockStorageDriver since boot.
    private func diskCounters() -> (read: UInt64, write: UInt64) {
        var iter = io_iterator_t()
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iter) == KERN_SUCCESS
        else { return (0, 0) }
        defer { IOObjectRelease(iter) }

        var read: UInt64 = 0, write: UInt64 = 0
        var entry = IOIteratorNext(iter)
        while entry != 0 {
            if let raw = IORegistryEntryCreateCFProperty(
                   entry, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
               let stats = raw as? [String: Any] {
                read &+= (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                write &+= (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iter)
        }
        return (read, write)
    }

    private func cpuTicks() -> (busy: UInt64, total: UInt64) {
        var load = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, 0) }
        let user = UInt64(load.cpu_ticks.0), sys = UInt64(load.cpu_ticks.1)
        let idle = UInt64(load.cpu_ticks.2), nice = UInt64(load.cpu_ticks.3)
        return (user &+ sys &+ nice, user &+ sys &+ nice &+ idle)
    }

    /// Combined %CPU of Spotlight processes (mds, mds_stores, mdworker*).
    private func mdsCPU() -> Double {
        let out = run("/bin/ps", ["-axo", "pcpu=,comm="])
        var total = 0.0
        for rawLine in out.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let sp = line.firstIndex(of: " "), let cpu = Double(line[..<sp]) else { continue }
            let path = line[line.index(after: sp)...].trimmingCharacters(in: .whitespaces)
            let comm = URL(fileURLWithPath: path).lastPathComponent
            if comm == "mds" || comm == "mds_stores" || comm.hasPrefix("mdworker") {
                total += cpu
            }
        }
        return total
    }

    /// kernel_task %CPU via `top -l 2 -pid 0` (second sample is the live one;
    /// the first reports since-boot averages). Costs ~1s wall time.
    private func kernelTaskCPU() -> Double {
        let out = run("/usr/bin/top", ["-l", "2", "-pid", "0", "-stats", "pid,cpu,command", "-n", "1"])
        var value = 0.0
        for rawLine in out.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("0 ") || line.hasPrefix("0\t") else { continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count >= 3, let v = Double(parts[1]) { value = v }
        }
        return value
    }

    private func run(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
