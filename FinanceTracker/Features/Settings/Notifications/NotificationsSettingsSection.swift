import SwiftUI
import UserNotifications

struct NotificationsSettingsSection: View {
    @Environment(\.recurringReminders) private var reminders

    var body: some View {
        List {
            if reminders?.scheduler.authorizationStatus == .denied || reminders?.dailyScheduler.authorizationStatus == .denied {
                Section {
                    NotificationPermissionNotice()
                }
            }
            RecurringNotificationsSettingsSection()
            DailyExpenseReminderSettingsSection()
        }
        .settingsBackground()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shared toggle and permission request handling for reminder settings sections.
struct ReminderSettingsToggle: View {
    @Environment(\.recurringReminders) private var reminders

    let title: LocalizedStringKey
    @Binding var isEnabled: Bool
    let permissionDenied: Bool
    @Binding var permissionError: String?
    @State private var isRequestingPermission = false

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { isEnabled && !permissionDenied },
            set: { setEnabled($0) }
        ))
        .disabled(isRequestingPermission || permissionDenied)
    }

    private func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        permissionError = nil
        guard enabled, reminders != nil else {
            reminders?.refresh()
            return
        }
        isRequestingPermission = true
        Task { @MainActor in
            defer {
                isRequestingPermission = false
                reminders?.refresh()
            }
            do {
                _ = try await UNUserNotificationCenter.requestReminderPermissionIfNeeded()
            } catch {
                permissionError = error.localizedDescription
                isEnabled = false
            }
        }
    }
}

private struct RecurringNotificationsSettingsSection: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.recurringReminders) private var reminders
    @State private var permissionError: String?

    private var permissionDenied: Bool {
        reminders?.scheduler.authorizationStatus == .denied
    }

    var body: some View {
        @Bindable var config = config
        Section {
            ReminderSettingsToggle(
                title: "Bill Reminders",
                isEnabled: $config.billRemindersEnabled,
                permissionDenied: permissionDenied,
                permissionError: $permissionError
            )
            .accessibilityIdentifier("bill-reminders-toggle")

            if config.billRemindersEnabled && !permissionDenied {
                Picker("Remind Me", selection: $config.billReminderDaysBefore) {
                    Text("1 day before").tag(1)
                    ForEach(2...7, id: \.self) { days in
                        Text("\(days) days before").tag(days)
                    }
                }
                .accessibilityIdentifier("bill-reminder-days")
                .accessibilityValue(config.billReminderDaysBefore == 1
                    ? Text("1 day before")
                    : Text("\(config.billReminderDaysBefore) days before"))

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
                if let permissionError {
                    Text("Could not enable reminders: \(permissionError)")
                }
            }
        }
    }
}
