import Foundation

@main
enum Bootstrap {
    static func main() {
        // `Canary --sample` prints one JSON sample and exits — used to verify
        // the probes without launching the menu bar UI.
        if CommandLine.arguments.contains("--sample") {
            let sampler = Sampler()
            _ = sampler.sample()                    // prime rate counters
            Thread.sleep(forTimeInterval: 2)
            let s = sampler.sample()
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            enc.dateEncodingStrategy = .iso8601
            if let data = try? enc.encode(s), let str = String(data: data, encoding: .utf8) {
                print(str)
            }
            return
        }
        CanaryApp.main()
    }
}
