import AppKit
import SwiftUI

struct ReportView: View {
    let text: String
    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .frame(minWidth: 620, minHeight: 460)
    }
}

/// Plain AppKit window so no SwiftUI Window scene auto-opens at launch.
final class ReportWindowController {
    static let shared = ReportWindowController()
    private var window: NSWindow?

    func show(text: String) {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false)
            w.title = "Canary — Flight Report"
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.contentView = NSHostingView(rootView: ReportView(text: text))
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
