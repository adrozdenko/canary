import Foundation
import ServiceManagement

final class MonitorModel: ObservableObject {
    static let shared = MonitorModel()

    @Published var latest: Sample?
    @Published var statuses: [MetricStatus] = []
    @Published var overall: Level = .ok
    @Published var prePanic = false
    @Published var panicReport: String = ""
    @Published var lastPanicName: String?
    @Published var launchAtLogin: Bool = false

    let recorder = FlightRecorder()
    private let sampler = Sampler()
    private let alerter = Alerter()
    private let scanner = PanicScanner()
    private let queue = DispatchQueue(label: "canary.sampler", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var panicTimer: DispatchSourceTimer?
    private var pressureSource: DispatchSourceMemoryPressure?
    private var started = false

    var launchAtLoginAvailable: Bool { Alerter.isBundled }

    func start() {
        guard !started else { return }
        started = true

        if launchAtLoginAvailable {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
        loadLatestReport()

        timer = DispatchSource.makeTimerSource(queue: queue)
        timer?.schedule(deadline: .now() + 1, repeating: 30)
        timer?.setEventHandler { [weak self] in self?.tick() }
        timer?.resume()

        panicTimer = DispatchSource.makeTimerSource(queue: queue)
        panicTimer?.schedule(deadline: .now() + 5, repeating: 3600)
        panicTimer?.setEventHandler { [weak self] in self?.panicCheck() }
        panicTimer?.resume()

        // Kernel-driven pressure events give instant reaction between polls.
        pressureSource = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical], queue: queue)
        pressureSource?.setEventHandler { [weak self] in self?.tick() }
        pressureSource?.resume()
    }

    private func tick() {
        let s = sampler.sample()
        recorder.append(s)
        let th = Thresholds.standard
        let sts = th.evaluate(s)
        let pre = th.prePanic(s)
        let coreMax = sts.filter(\.core).map(\.level).max() ?? .ok
        let supportMax = sts.filter { !$0.core }.map(\.level).max() ?? .ok
        let ov: Level = pre ? .crit : max(coreMax, min(supportMax, .warn))
        alerter.process(statuses: sts, prePanic: pre, overall: ov)
        DispatchQueue.main.async {
            self.latest = s
            self.statuses = sts
            self.prePanic = pre
            self.overall = ov
        }
    }

    private func panicCheck() {
        for e in scanner.newEvents() {
            let rep = scanner.report(for: e, recorder: recorder)
            scanner.markSeen(e)
            DispatchQueue.main.async {
                self.panicReport = rep
                self.lastPanicName = e.name
            }
            alerter.notify(
                title: "Canary — kernel panic detected",
                body: "Pre-panic flight report for \(e.name) is ready in the Canary menu.",
                critical: true)
        }
    }

    /// Restores the most recent saved panic report after a restart; the menu
    /// banner is shown only while the panic is fresh (< 48 h).
    private func loadLatestReport() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: recorder.reportsDir, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        func mtime(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
        }
        guard let latest = files.filter({ $0.pathExtension == "txt" })
            .max(by: { mtime($0) < mtime($1) }) else { return }
        panicReport = (try? String(contentsOf: latest, encoding: .utf8)) ?? ""
        if Date().timeIntervalSince(mtime(latest)) < 48 * 3600 {
            lastPanicName = latest.deletingPathExtension().lastPathComponent
        }
    }

    /// Panic report if one exists, otherwise a live summary of the last hour.
    func currentReportText() -> String {
        if !panicReport.isEmpty { return panicReport }
        let now = Date()
        return Reporter.render(
            samples: recorder.samples(from: now.addingTimeInterval(-3600), to: now),
            title: "CANARY — LAST 60 MINUTES",
            subtitle: "Live conditions summary (no new panic detected).")
    }

    func setLaunchAtLogin(_ on: Bool) {
        guard launchAtLoginAvailable else { return }
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launchAtLogin = on
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
