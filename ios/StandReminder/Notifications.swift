import UserNotifications

// iOS cannot run a timer in the background, so the next slots are scheduled as local
// notifications. iOS keeps at most 64 pending, so open the app every few working days.
let maxScheduledSlots = 60

/// Shows the banner even while the app is open.
final class ForegroundNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

func requestNotificationPermission() {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
}

func makeNotification(isStand: Bool, standMinutes: Int) -> UNMutableNotificationContent {
    let content = UNMutableNotificationContent()
    content.sound = .default
    if isStand {
        content.title = t("notif_stand_title")
        content.body = t("notif_stand_body", ["minutes": String(standMinutes)])
    } else {
        content.title = t("notif_sit_title")
        content.body = t("notif_sit_body", ["minutes": String(standMinutes)])
    }
    return content
}

/// Replaces all pending notifications with the next slots. Call it whenever a setting changes.
func rescheduleNotifications(_ settings: Settings) {
    let center = UNUserNotificationCenter.current()
    center.removeAllPendingNotificationRequests()
    if settings.paused { return }

    for slot in upcomingSlots(settings, after: Date(), count: maxScheduledSlots) {
        let seconds = slot.time.timeIntervalSinceNow
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let identifier = "slot-\(Int(slot.time.timeIntervalSince1970))"
        center.add(UNNotificationRequest(identifier: identifier, content: makeNotification(isStand: slot.isStand, standMinutes: settings.standMinutes), trigger: trigger))
    }
}

func sendTestNotification() {
    let content = UNMutableNotificationContent()
    content.title = t("notif_test_title")
    content.body = t("notif_test_body")
    content.sound = .default
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test", content: content, trigger: trigger))
}
