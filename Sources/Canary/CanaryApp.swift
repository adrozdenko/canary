import SwiftUI
import AppKit
import UserNotifications

struct CanaryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = MonitorModel.shared

    var body: some Scene {
        MenuBarExtra {
            StatusView().environmentObject(model)
        } label: {
            MenuBarLabel(level: model.overall)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let level: Level
    var body: some View {
        switch level {
        case .ok: Image(systemName: "bird")
        case .warn: Image(systemName: "exclamationmark.triangle.fill")
        case .crit: Image(systemName: "exclamationmark.octagon.fill")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if Alerter.isBundled {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        MonitorModel.shared.start()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
