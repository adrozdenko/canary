import SwiftUI
import AppKit

extension Level {
    var color: Color {
        switch self {
        case .ok: return .green
        case .warn: return .yellow
        case .crit: return .red
        }
    }
}

struct StatusView: View {
    @EnvironmentObject var model: MonitorModel

    private var lastSampleText: String {
        guard let t = model.latest?.time else { return "Waiting for first sample…" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return "Last sample \(f.string(from: t)) · every 30 s"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(model.overall.color).frame(width: 10, height: 10)
                Text("Canary").font(.headline)
                Spacer()
                Text(model.overall.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if model.prePanic {
                Label("Pre-panic pattern active — save your work",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 6))
            }

            if let panic = model.lastPanicName {
                Label("Panic report ready: \(panic)", systemImage: "doc.text.magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            ForEach(model.statuses, id: \.name) { st in
                HStack(spacing: 8) {
                    Circle().fill(st.level.color).frame(width: 7, height: 7)
                    Text(st.name).font(.callout)
                    Spacer()
                    Text(st.value)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(st.level == .ok ? .secondary : .primary)
                }
            }

            Divider()

            Text(lastSampleText)
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Flight Report") {
                    ReportWindowController.shared.show(text: model.currentReportText())
                }
                Button("Log Folder") {
                    NSWorkspace.shared.open(model.recorder.dir)
                }
                if model.launchAtLoginAvailable {
                    Toggle("Login", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }))
                        .toggleStyle(.checkbox)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 340)
    }
}
