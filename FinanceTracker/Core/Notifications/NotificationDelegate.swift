import Observation
import UserNotifications

/// Without a delegate, iOS silently drops notifications that fire while the app is foreground.
@Observable
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    @MainActor var dashboardRequested = false

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let identifier = response.notification.request.identifier
        await MainActor.run {
            if RecurringReminderPlan.owns(identifier) || identifier == DailyExpenseReminderScheduler.identifier {
                dashboardRequested = true
            }
        }
    }
}
