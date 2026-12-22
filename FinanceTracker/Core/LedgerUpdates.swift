import CoreData
import Foundation
import OSLog
import Observation
import SageKit
import SwiftData
import SwiftUI
import WidgetKit

/// The app can save through Siri or Shortcuts without ever opening a scene.
@MainActor @Observable
final class LedgerUpdates {
    private static let logger = Logger(subsystem: "me.enzottic.FinanceTracker", category: "WatchSync")

    private(set) var referenceDate = Date.now
    /// Changes after every save, deletion or iCloud import.
    private(set) var revision = 0
    let billReminders: RecurringReminderScheduler
    let dailyReminder: DailyExpenseReminderScheduler
    private let recurringExpenses: RecurringExpenseCoordinator?
    private let spotlight: ExpenseSpotlightIndexer?
    private let container: ModelContainer
    private let configuration: AppConfiguration
    private let isOnboarded: () -> Bool
    private let reloadWidgets: @MainActor () -> Void
    private let send: (@MainActor (WatchSnapshot) -> Void)?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pendingPublish: Task<Void, Never>?

    init(
        container: ModelContainer,
        configuration: AppConfiguration,
        recurringExpenses: RecurringExpenseCoordinator? = nil,
        spotlight: ExpenseSpotlightIndexer? = nil,
        notifications: (any NotificationClient)? = nil,
        defaults: UserDefaults = SagePreferences.defaults,
        isOnboarded: @escaping () -> Bool = { UserDefaults.standard.bool(forKey: "hasOpenedAppOnce") },
        reloadWidgets: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() },
        send: (@MainActor (WatchSnapshot) -> Void)? = nil
    ) {
        self.container = container
        self.configuration = configuration
        self.recurringExpenses = recurringExpenses
        self.spotlight = spotlight
        billReminders = RecurringReminderScheduler(defaults: defaults, client: notifications)
        dailyReminder = DailyExpenseReminderScheduler(client: notifications)
        self.isOnboarded = isOnboarded
        self.reloadWidgets = reloadWidgets
        self.send = send

        observeDisplaySettings()
        observeReminderSettings()

        for name in [ModelContext.didSave, DataDeletion.didDelete] {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] notification in
                guard (notification.object as? ModelContext)?.container === container else { return }
                MainActor.assumeIsolated { self?.ledgerChanged() }
            })
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event, event.type == .import else { return }
            MainActor.assumeIsolated {
                self?.recurringExpenses?.handleImportEvent(event)
                if event.endDate != nil, event.succeeded { self?.ledgerChanged() }
            }
        })

        var clockChanges: [Notification.Name] = [
            .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification, .NSCalendarDayChanged
        ]
        #if os(macOS)
        clockChanges.append(.NSSystemClockDidChange)
        #else
        clockChanges.append(UIApplication.significantTimeChangeNotification)
        #endif
        for name in clockChanges {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.referenceDate = .now
                    self?.refreshReminders()
                    self?.schedulePublish()
                }
            })
        }
        spotlight?.scheduleUpdate()
        recurringExpenses?.start()
    }

    func becameActive() {
        referenceDate = .now
        configuration.recheckPreferences()
        recurringExpenses?.becameActive()
        spotlight?.scheduleUpdate()
        refreshReminders()
        publishWatch()
    }

    func enteredBackground() {
        // Flush a recent edit before suspension, even if the debounce hasn't fired.
        if pendingPublish != nil { publish() } else { publishWatch() }
    }

    private func ledgerChanged() {
        revision += 1
        spotlight?.scheduleUpdate(after: .seconds(1))
        refreshReminders()
        schedulePublish()
    }

    private func observeReminderSettings() {
        withObservationTracking {
            refreshReminders()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeReminderSettings() }
        }
    }

    func refreshReminders() {
        dailyReminder.refresh(
            enabled: configuration.dailyExpenseReminderEnabled,
            timeMinutes: configuration.dailyExpenseReminderTimeMinutes
        )

        let days = configuration.billReminderDaysBefore
        let time = configuration.billReminderTimeMinutes
        let hideDetails = configuration.hideBillReminderDetails
        let currency = configuration.ledgerCurrencyCode
        billReminders.refresh(enabled: configuration.billRemindersEnabled, hideDetails: hideDetails) { [container] in
            // Read saved rules, not unsaved edits in a screen's context.
            let context = ModelContext(container)
            let rules = try context.fetch(FetchDescriptor<RecurringExpenseRule>())
            return try RecurringReminderPlan.summaries(
                rules: rules, daysBefore: days, timeMinutes: time, hideDetails: hideDetails,
                currencyCode: currency, now: .now
            )
        }
    }

    private func observeDisplaySettings() {
        withObservationTracking {
            _ = (configuration.budget, configuration.ledgerCurrencyCode, configuration.categoryColors,
                 configuration.expenseColorSource)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeDisplaySettings()
                self?.schedulePublish()
            }
        }
    }

    func publish() {
        pendingPublish?.cancel()
        pendingPublish = nil
        reloadWidgets()
        publishWatch()
    }

    private func publishWatch() {
        guard let send, isOnboarded() else { return }

        do {
            guard let snapshot = try WatchSnapshotBuilder.makeSnapshot(container: container, configuration: configuration) else { return }
            send(snapshot)
        } catch {
            Self.logger.error("Could not prepare Watch snapshot: \(error.localizedDescription)")
        }
    }

    private func schedulePublish() {
        pendingPublish?.cancel()
        pendingPublish = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.publish()
        }
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        pendingPublish?.cancel()
    }
}
