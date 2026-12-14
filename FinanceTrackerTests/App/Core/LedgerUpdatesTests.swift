import Foundation
import SwiftData
import SwiftUI
import Testing
import UserNotifications
@testable import SageKit

@Suite("Ledger updates")
@MainActor
final class LedgerUpdatesTests {
    private let container: ModelContainer
    private let configuration = AppConfiguration.preview
    private let notifications = TestNotificationClient()
    private let suite = "LedgerUpdatesTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private var snapshots: [WatchSnapshot] = []
    private var widgetReloads = 0
    private var onboarded = true
    private lazy var updates = LedgerUpdates(
        container: container, configuration: configuration, notifications: notifications, defaults: defaults,
        isOnboarded: { [weak self] in self?.onboarded == true },
        reloadWidgets: { [weak self] in self?.widgetReloads += 1 },
        send: { [weak self] in self?.snapshots.append($0) }
    )

    init() throws {
        container = try SageModelContainer.make(for: .test)
        defaults = try #require(UserDefaults(suiteName: suite))
        _ = updates
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: suite)
    }

    @Test
    func intentSavesInAnotherContextPublishOnce() async throws {
        let store = ExpenseStore(modelContainer: container)
        _ = try store.addExpenseAndSave(Expense(name: "Coffee", amount: 4.5, category: .wants), tagIDs: [])
        _ = try store.addExpenseAndSave(Expense(name: "Lunch", amount: 12, category: .wants), tagIDs: [])
        try await waitUntil { !snapshots.isEmpty }
        try await Task.sleep(for: .milliseconds(300))
        #expect(widgetReloads == 1)
        #expect(snapshots.map(\.totalSpent) == [16.5])
    }

    @Test
    func watchIgnoresPendingEditsAndFollowsBulkExpenseDeletion() async throws {
        let expense = Expense(name: "Coffee", amount: 4)
        let context = container.mainContext
        context.autosaveEnabled = false
        context.insert(expense)
        try context.save()
        expense.amount = 10
        updates.enteredBackground()
        #expect(snapshots.map(\.totalSpent) == [4])
        context.rollback()
        try DataDeletion.expensesOnly.perform(in: context)
        try await waitUntil { snapshots.last?.totalSpent == 0 }
        #expect(widgetReloads == 2)
    }

    @Test
    func displayChangesPublishWithoutALedgerSave() async throws {
        configuration.totalMonthlyIncome = 1000
        configuration.updateWants(0.4)
        try await waitUntil { widgetReloads == 1 }
        let snapshot = try #require(snapshots.first)
        #expect(snapshot.monthlyBudget == 1000)
        #expect(snapshot.categories.first { $0.categoryName == "Wants" }?.monthlyBudget == 400)

        configuration.ledgerCurrencyCode = "EUR"
        try await waitUntil { snapshots.last?.currencyCode == "EUR" }
        configuration.categoryColors.needs = .red
        try await waitUntil { widgetReloads == 3 }
        configuration.expenseColorSource = .tag
        try await waitUntil { widgetReloads == 4 }
    }

    @Test
    func reminderChangesAndSavedRulesRescheduleWithoutVisitingSettings() async throws {
        configuration.dailyExpenseReminderEnabled = true
        configuration.dailyExpenseReminderTimeMinutes = 735
        configuration.billRemindersEnabled = true
        try await waitUntil { notifications.pending.count == 1 }
        let daily = try #require(notifications.pending.first?.trigger as? UNCalendarNotificationTrigger)
        #expect(daily.dateComponents == DateComponents(hour: 12, minute: 15))

        let due = try #require(Calendar.current.date(byAdding: .day, value: 5, to: .now))
        container.mainContext.insert(RecurringExpenseRule(
            name: "Internet", amount: 50, note: "", category: .needs, frequency: .monthly, startDate: due, endDate: due
        ))
        try container.mainContext.save()
        try await waitUntil { notifications.pending.count == 2 }
        configuration.billRemindersEnabled = false
        configuration.dailyExpenseReminderEnabled = false
        try await waitUntil { notifications.pending.isEmpty }
    }

    @Test
    func savesToOtherContainersAreIgnored() async throws {
        let other = try SageModelContainer.make(for: .test)
        other.mainContext.insert(Expense(name: "Elsewhere", amount: 1))
        try other.mainContext.save()
        try await Task.sleep(for: .milliseconds(400))
        #expect(snapshots.isEmpty)
        #expect(widgetReloads == 0)
    }

    @Test
    func resetPublishesAnEmptyWatchBeforeOnboardingPausesDelivery() async throws {
        container.mainContext.insert(Expense(name: "Coffee", amount: 4.5))
        try container.mainContext.save()
        try await waitUntil { snapshots.last?.totalSpent == 4.5 }
        try DataDeletion.expensesAndRecurringRules.perform(in: container.mainContext)
        configuration.resetAllSettings()
        updates.publish()
        onboarded = false
        updates.enteredBackground()
        try await Task.sleep(for: .milliseconds(400))
        #expect(snapshots.map(\.totalSpent) == [4.5, 0])
        #expect(snapshots.last?.monthlyBudget == 0)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition())
    }
}
