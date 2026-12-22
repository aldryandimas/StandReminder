import SwiftUI
import UserNotifications

@main
struct StandReminderApp: App {
    @StateObject private var settings = Settings()
    @Environment(\.scenePhase) private var scenePhase
    private let notificationDelegate = ForegroundNotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        requestNotificationPermission()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(settings: settings)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { rescheduleNotifications(settings) }
        }
    }
}
