import SwiftUI

struct DailyExpenseReminderSettingsSection: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.recurringReminders) private var reminders
    @State private var permissionError: String?

    private var permissionDenied: Bool {
        reminders?.dailyScheduler.authorizationStatus == .denied
    }

    var body: some View {
        @Bindable var config = config
        Section {
            ReminderSettingsToggle(
                title: "Daily Reminder",
                isEnabled: $config.dailyExpenseReminderEnabled,
                permissionDenied: permissionDenied,
                permissionError: $permissionError
            )
            .accessibilityIdentifier("daily-expense-reminder-toggle")

            if config.dailyExpenseReminderEnabled && !permissionDenied {
                ReminderTimePicker(minutes: $config.dailyExpenseReminderTimeMinutes)
                    .accessibilityIdentifier("daily-expense-reminder-time")
            }
        } header: {
            Text("Daily Reminder")
        } footer: {
            if let permissionError {
                Text("Could not enable reminders: \(permissionError)")
            }
        }
    }
}
