import SwiftUI
import UserNotifications

struct NotificationsSettingsSection: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(LedgerUpdates.self) private var updates: LedgerUpdates?
    @State private var requestingPermission = false
    @State private var permissionError: String?

    private var denied: Bool {
        updates?.billReminders.authorizationStatus == .denied || updates?.dailyReminder.authorizationStatus == .denied
    }

    private var needsPermission: Bool {
        (config.billRemindersEnabled || config.dailyExpenseReminderEnabled)
            && updates?.dailyReminder.authorizationStatus == .notDetermined
    }

    var body: some View {
        @Bindable var config = config
        SageList {
            if denied {
                Section { NotificationPermissionNotice() }
            } else if needsPermission {
                Section {
                    NotificationPermissionNotice { requestPermission() }
                        .disabled(requestingPermission)
                }
            }
            Section {
                reminderToggle("Bill Reminders", isOn: $config.billRemindersEnabled)
                    .accessibilityIdentifier("bill-reminders-toggle")

                if config.billRemindersEnabled && !denied {
                    Picker("Remind Me", selection: $config.billReminderDaysBefore) {
                        Text("1 day before").tag(1)
                        ForEach(2...7, id: \.self) { days in
                            Text("\(days) days before").tag(days)
                        }
                    }
                    .accessibilityIdentifier("bill-reminder-days")

                    ReminderTimePicker(minutes: $config.billReminderTimeMinutes)
                        .accessibilityIdentifier("bill-reminder-time")

                    Toggle("Hide Expense Details", isOn: $config.hideBillReminderDetails)
                        .accessibilityIdentifier("bill-reminder-privacy")
                }
            } header: {
                Text("Recurring Notifications")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("One summary at your chosen local time for all recurring expenses scheduled on the target day.")
                    if let error = updates?.billReminders.errorMessage { Text(error) }
                }
            }
            Section {
                reminderToggle("Daily Reminder", isOn: $config.dailyExpenseReminderEnabled)
                    .accessibilityIdentifier("daily-expense-reminder-toggle")

                if config.dailyExpenseReminderEnabled && !denied {
                    ReminderTimePicker(minutes: $config.dailyExpenseReminderTimeMinutes)
                        .accessibilityIdentifier("daily-expense-reminder-time")
                }
            } header: {
                Text("Daily Reminder")
            } footer: {
                if let error = updates?.dailyReminder.errorMessage { Text(error) }
            }
        }
        .gradientBackground()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert("Could not enable reminders", message: $permissionError)
    }

    private func reminderToggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: Binding(
            get: { isOn.wrappedValue && !denied },
            set: { enabled in
                guard enabled, updates != nil else {
                    isOn.wrappedValue = enabled
                    return
                }
                requestPermission { isOn.wrappedValue = true }
            }
        ))
        .disabled(requestingPermission || denied)
    }

    private func requestPermission(then enable: @escaping () -> Void = {}) {
        requestingPermission = true
        Task {
            defer { requestingPermission = false }
            do {
                _ = try await UNNotificationClient().requestPermissionIfNeeded()
                updates?.refreshReminders()
                // The notice reads the refreshed status, so wait for it before turning a reminder on.
                await updates?.dailyReminder.waitUntilIdle()
                enable()
            } catch {
                permissionError = error.localizedDescription
            }
        }
    }
}
