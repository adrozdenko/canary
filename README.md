<p align="center">
  <img src="docs/icon-1024.png" width="140" alt="Canary app icon">
</p>

# 🐤 Canary

> A tiny macOS menu bar app that warns you **before** your Mac kernel-panics — and keeps a flight recorder so that if it dies anyway, you finally know why.

![CI](https://github.com/adrozdenko/canary/actions/workflows/ci.yml/badge.svg)
![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue)
![Swift](https://img.shields.io/badge/swift-5.9%2B-orange)
![License](https://img.shields.io/badge/license-MIT-green)
![Dependencies](https://img.shields.io/badge/dependencies-zero-brightgreen)

<p align="center">
  <img src="docs/screenshot.png" width="480" alt="Canary menu bar panel showing live system metrics with color-coded status">
</p>

## Why

One night my MacBook died with this:

```
panic(cpu 1 caller 0x...): watchdog timeout: no checkins from watchdogd in 90 seconds
```

A **watchdog panic** isn't an app crash — it's the kernel deliberately rebooting because the entire system was frozen for 90+ seconds. The panic log told the story only *after* the fact: 13 swapfiles and `LOW swap space`, the memory compressor at 40%/69% of its limits, and Spotlight's `mds` wedged in encrypted APFS I/O while the storage path was saturated with swap traffic.

Every one of those signals was visible in userspace *for an hour before the crash*. Nothing was watching. macOS keeps no history, so post-mortem you get a stack trace and zero context.

Canary fixes both problems:

1. **Early warning** — it notifies you when the pre-panic pattern forms, while you still have a live machine to save your work on.
2. **Flight recorder** — it logs a sample every 30 seconds, and when a new kernel panic report appears, it renders *what the system looked like in the 60 minutes before death*.

## What it watches

Every metric maps to a line of evidence from a real watchdog-panic log:

| Metric | Source | Why it matters |
| ------ | ------ | -------------- |
| Memory pressure | `kern.memorystatus_vm_pressure_level` + kernel `DispatchSource` events | The macOS-native health gauge; `Warning`/`Critical` precede jetsam kills and swap storms |
| Swap used + swapfile count | `vm.swapusage`, `/private/var/vm` | *"13 swapfiles and LOW swap space"* — the panic's smoking gun |
| Compressor size | `host_statistics64` | The panic log reports it as % of limits; it grows as RAM runs out |
| Free RAM | `host_statistics64` | Informational — macOS keeps this near zero by design |
| Disk free space | Data volume capacity | Low disk chokes swap allocation and turns memory pressure fatal |
| Disk read/write throughput | IOKit `IOBlockStorageDriver` statistics | A saturated storage path is what actually starves `watchdogd` |
| Spotlight CPU | `mds` + `mds_stores` + `mdworker*` via `ps` | The process most often caught grinding encrypted APFS I/O |
| `kernel_task` CPU | `top -pid 0` | High sustained values mean the kernel is drowning in compression/swap work |
| System CPU | `host_cpu_load_info` deltas | Context for everything above |

## Features

- **Color-coded menu bar** — 🐤 nominal, ⚠️ elevated, 🛑 critical, with a live stats panel
- **Two-tier status logic** — core risk metrics (pressure, swap, compressor, disk) can drive Critical on their own; noisy CPU-style indicators cap at Elevated so a Spotlight re-index doesn't cry wolf
- **Pre-panic pattern alert** — an explicit composite (pressure + heavy swap + disk churn *together*) that fires loudly, because that combination is the actual killer
- **Threshold notifications** with 30-minute cooldowns; escalations always fire, recoveries send one "all clear"
- **Flight recorder** — daily JSONL under `~/Library/Application Support/Canary/`, 7-day retention
- **Automatic post-panic report** — scans `/Library/Logs/DiagnosticReports` on launch and hourly; a new panic file produces a "last 60 minutes" report with metric ranges and a memory-pressure timeline
- **Launch at login** via `SMAppService`
- **Zero dependencies** — pure Swift + system frameworks, one small binary

## Install

Requires macOS 14+ and Xcode 15+ (or Command Line Tools with a recent Swift toolchain).

```sh
git clone https://github.com/adrozdenko/canary.git
cd canary
./build.sh          # builds, bundles, ad-hoc signs, installs to ~/Applications
open ~/Applications/Canary.app
```

Click **Allow** when macOS asks for notification permission — that's the whole point.

To update: `git pull && ./build.sh` and relaunch.

### Try the probes without the UI

```sh
swift build
.build/debug/Canary --sample
```

prints one JSON sample:

```json
{
  "compressorGB" : 7.59,
  "diskFreeGB" : 99.75,
  "kernelTaskCPU" : 20.3,
  "mdsCPU" : 287.4,
  "pressure" : 1,
  "swapFiles" : 0,
  "swapUsedGB" : 0,
  "writeMBs" : 0.98
}
```

## How it works

```
Sources/Canary/
├── Bootstrap.swift       entry point; `--sample` CLI mode
├── CanaryApp.swift       MenuBarExtra scene + app delegate
├── Sampler.swift         all metric probes (sysctl, Mach, IOKit, ps, top)
├── Sample.swift          one flight-recorder data point (Codable)
├── Thresholds.swift      levels, defaults, pre-panic composite  ← tune here
├── Alerter.swift         notifications with cooldown/escalation logic
├── FlightRecorder.swift  daily JSONL log, 7-day retention
├── PanicScanner.swift    DiagnosticReports watcher → post-panic reports
├── Reporter.swift        plain-text report renderer
├── StatusView.swift      the menu panel
└── ReportWindow.swift    AppKit window hosting the report view
```

A `DispatchSourceTimer` samples every 30 s on a utility queue; a kernel `DispatchSourceMemoryPressure` triggers an immediate extra sample the moment pressure jumps, so you're never a poll-interval late.

Data lives in `~/Library/Application Support/Canary/`:

- `flight-YYYY-MM-DD.jsonl` — one sample per line
- `reports/panic-*.txt` — generated post-panic reports

## Tuning

Defaults in [`Thresholds.swift`](Sources/Canary/Thresholds.swift) are calibrated for a 24 GB Apple Silicon machine — swap warn/crit at 6/10 GB, disk free warn/crit at 40/20 GB, and so on. If your RAM or disk differs a lot, scale to taste; compressor thresholds already auto-scale as a fraction of installed RAM.

## Contributing

Issues and PRs welcome. The bar for new metrics: it must be readable from userspace without root, and it must plausibly appear in a real panic log's evidence chain. `swift build && .build/debug/Canary --sample` is the quickest smoke test.

## License

[MIT](LICENSE) © 2026 Andrii Drozdenko
