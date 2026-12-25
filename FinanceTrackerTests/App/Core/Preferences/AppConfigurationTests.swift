import Foundation
import Observation
import SageKit
import SwiftUI
import Testing

@Suite("App configuration integration", .serialized)
@MainActor
struct AppConfigurationTests {
    private typealias Key = PreferenceSyncService.Key

    @Test
    func previewEditsAndResetDoNotPersist() {
        let defaults = SagePreferences.defaults
        let storedValues = defaults.dictionaryRepresentation() as NSDictionary
        let config = AppConfiguration.preview

        config.totalMonthlyIncome = 9000
        config.selectedAppearance = .dark
        config.smartTaggingMode = .both
        config.updateNeeds(0.6)
        config.updateWants(0.2)
        config.dashboardWidgetOrder.reverse()
        config.categoryColors = CategoryColors(needs: .red, wants: .green, savings: .blue)
        config.expenseColorSource = .tag
        config.billRemindersEnabled = true
        config.billReminderDaysBefore = 7
        config.hideBillReminderDetails = false
        config.billReminderTimeMinutes = 0
        config.dailyExpenseReminderEnabled = true
        config.dailyExpenseReminderTimeMinutes = 1439
        config.recheckPreferences()
        config.markSetupComplete()
        config.ledgerCurrencyCode = "EUR"
        #expect(config.cloudSyncStatus == .stopped)
        #expect(storedValues.isEqual(to: defaults.dictionaryRepresentation()))

        let freshPreview = AppConfiguration.preview
        #expect(freshPreview.totalMonthlyIncome == 5_000)
        #expect(freshPreview.ledgerCurrencyCode == "USD")
        config.resetAllSettings()
        #expect(storedValues.isEqual(to: defaults.dictionaryRepresentation()))
    }

    @Test
    func localOnlyConfigurationLoadsSavedSettingsAndPersistsCurrency() throws {
        let fixture = try Fixture()
        fixture.defaults.set(3200, forKey: Key.totalMonthlyIncome.storageKey)
        fixture.defaults.set("Dark", forKey: Key.appearance.storageKey)
        let config = fixture.config

        #expect(config.totalMonthlyIncome == 3200)
        #expect(config.selectedAppearance == .dark)
        #expect(config.smartTaggingMode == .history)
        #expect(config.ledgerCurrencyCode == LedgerCurrency.suggestedCode())
        config.ledgerCurrencyCode = "GBP"
        #expect(fixture.defaults.string(forKey: LedgerCurrency.storageKey) == "GBP")
        #expect(fixture.makeConfiguration().ledgerCurrencyCode == "GBP")
    }

    @Test
    func dashboardOrderPersistsLocallyAndIgnoresCloudChanges() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = "USD"
        let config = fixture.config
        #expect(fixture.defaults.stringArray(forKey: "dashboardWidgetOrder") == DashboardWidget.defaultOrder.map(\.rawValue))
        let order = Array(DashboardWidget.defaultOrder(isPad: false).reversed())
        fixture.cloud.operations.removeAll()
        config.dashboardWidgetOrder = order
        #expect(fixture.cloud.operations.isEmpty)
        #expect(fixture.defaults.stringArray(forKey: "dashboardWidgetOrder") == order.map(\.rawValue))
        #expect(fixture.makeConfiguration().dashboardWidgetOrder == order)

        fixture.cloud.values["dashboardWidgetOrder"] = ["needs", "savings"]
        fixture.post(keys: ["dashboardWidgetOrder"])
        await drainNotifications()
        #expect(config.dashboardWidgetOrder == order)
        #expect(!fixture.cloud.writtenKeys.contains("dashboardWidgetOrder"))

        let otherDevice = try Fixture()
        #expect(otherDevice.config.dashboardWidgetOrder == DashboardWidget.defaultOrder)
        otherDevice.defaults.set([], forKey: "dashboardWidgetOrder")
        #expect(otherDevice.makeConfiguration().dashboardWidgetOrder == DashboardWidget.defaultOrder)
        #expect(otherDevice.defaults.stringArray(forKey: "dashboardWidgetOrder") == DashboardWidget.defaultOrder.map(\.rawValue))
        config.dashboardWidgetOrder = DashboardWidget.defaultOrder
        #expect(fixture.makeConfiguration().dashboardWidgetOrder == DashboardWidget.defaultOrder)
        #expect(!fixture.cloud.writtenKeys.contains("dashboardWidgetOrder"))

        config.dashboardWidgetOrder = order
        config.resetAllSettings()
        #expect(config.dashboardWidgetOrder == DashboardWidget.defaultOrder)
        #expect(fixture.defaults.stringArray(forKey: "dashboardWidgetOrder") == DashboardWidget.defaultOrder.map(\.rawValue))
    }

    #if DEBUG
    @Test
    func developmentCloudBuildsNeverTouchSyncedPreferences() throws {
        let fixture = try Fixture(supportsCloudSync: true)
        let config = AppConfiguration(
            defaults: fixture.defaults, supportsCloudSync: true, cloudEnvironment: .development,
            makeCloudStore: { fixture.acquisitions += 1; return fixture.cloud }, notificationCenter: fixture.notifications
        )
        config.ledgerCurrencyCode = "GBP"
        config.recheckPreferences()
        #expect(fixture.acquisitions == 0)
        #expect(fixture.cloud.operations.isEmpty)
    }

    @Test
    func devDefaultsNeverSyncAndPreserveProductionCurrency() throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set("EUR", forKey: "ledgerCurrencyCode")
        let config = AppConfiguration(defaults: fixture.defaults,
                                      makeCloudStore: {
            Issue.record("Dev configuration must never acquire an iCloud store")
            return fixture.cloud
        })
        #expect(!config.supportsCloudSync)
        #expect(config.cloudSyncStatus == .stopped)
        #expect(config.ledgerCurrencyCode == "USD")
        config.resetAllSettings()
        #expect(fixture.defaults.string(forKey: "ledgerCurrencyCode") == "EUR")
        #expect(!SageModelContainer.supportsCloudSync)
        #expect(fixture.cloud.operations.isEmpty)
    }
    #endif

    @Test
    func localOnlyEditsAndResetNeverAcquireCloudStorage() async throws {
        let fixture = try Fixture()
        fixture.cloud.values = ["isCloudSyncEnabled": true, "appearance": "Dark"]
        let config = fixture.config
        #expect(config.cloudSyncStatus == .stopped)
        #expect(config.selectedAppearance == .system)
        #expect(fixture.acquisitions == 0)
        #expect(fixture.cloud.operations.isEmpty)

        config.selectedAppearance = .light
        config.totalMonthlyIncome = 4200
        config.allocation = try #require(.init(needs: 0.6, wants: 0.25, savings: 0.15))
        config.updateNeeds(0.55)
        config.updateWants(0.2)
        config.smartTaggingMode = .both
        config.categoryColors = CategoryColors(needs: .red, wants: .green, savings: .blue)
        config.expenseColorSource = .tag
        config.billRemindersEnabled = true
        config.billReminderTimeMinutes = 1125
        config.dailyExpenseReminderEnabled = true
        config.dailyExpenseReminderTimeMinutes = 1260
        config.markSetupComplete()
        config.recheckPreferences()
        config.ledgerCurrencyCode = "USD"
        fixture.post(reason: NSUbiquitousKeyValueStoreAccountChange)
        await drainNotifications()
        #expect(config.cloudSyncStatus == .stopped)
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "USD")
        #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 4200)
        #expect(fixture.defaults.string(forKey: "appearance") == "Light")
        #expect(SmartTaggingMode.stored(in: fixture.defaults) == .both)
        #expect(fixture.defaults.bool(forKey: "billRemindersEnabled"))
        #expect(fixture.defaults.integer(forKey: "billReminderTimeMinutes") == 1125)
        #expect(fixture.defaults.bool(forKey: "dailyExpenseReminderEnabled"))
        #expect(fixture.defaults.integer(forKey: "dailyExpenseReminderTimeMinutes") == 1260)
        #expect(fixture.acquisitions == 0)
        #expect(fixture.cloud.operations.isEmpty)

        config.resetAllSettings()
        #expect(config.totalMonthlyIncome == 0)
        #expect(config.selectedAppearance == .system)
        #expect(config.smartTaggingMode == .history)
        #expect(SmartTaggingMode.stored(in: fixture.defaults) == nil)
        #expect(config.categoryColors == .default)
        #expect(config.expenseColorSource == .category)
        #expect(fixture.defaults.object(forKey: ExpenseColorSource.storageKey) == nil)
        #expect(!config.billRemindersEnabled)
        #expect(config.billReminderTimeMinutes == 540)
        #expect(!config.dailyExpenseReminderEnabled)
        #expect(config.dailyExpenseReminderTimeMinutes == 1200)
        #expect(config.ledgerCurrencyCode == LedgerCurrency.suggestedCode())
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == nil)
        #expect(fixture.defaults.object(forKey: "totalMonthlyIncome") == nil)
        #expect(fixture.acquisitions == 0)
        #expect(fixture.cloud.operations.isEmpty)
    }

    @Test
    func reminderSettingsPersistReloadAndResetWithoutCloudAccess() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        let keys = ["billRemindersEnabled", "billReminderTimeMinutes", "dailyExpenseReminderEnabled", "dailyExpenseReminderTimeMinutes"]
        fixture.cloud.values = [Key.ledgerCurrency.storageKey: "USD", keys[0]: true, keys[1]: 0, keys[2]: true, keys[3]: 0]
        func expectDefaults(_ config: AppConfiguration, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(!config.billRemindersEnabled, sourceLocation: sourceLocation)
            #expect(config.billReminderDaysBefore == 1, sourceLocation: sourceLocation)
            #expect(config.billReminderTimeMinutes == 540, sourceLocation: sourceLocation)
            #expect(config.hideBillReminderDetails, sourceLocation: sourceLocation)
            #expect(!config.dailyExpenseReminderEnabled, sourceLocation: sourceLocation)
            #expect(config.dailyExpenseReminderTimeMinutes == 1200, sourceLocation: sourceLocation)
        }
        func expectEdits(_ config: AppConfiguration, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(config.billRemindersEnabled, sourceLocation: sourceLocation)
            #expect(config.billReminderDaysBefore == 7, sourceLocation: sourceLocation)
            #expect(config.billReminderTimeMinutes == 1125, sourceLocation: sourceLocation)
            #expect(!config.hideBillReminderDetails, sourceLocation: sourceLocation)
            #expect(config.dailyExpenseReminderEnabled, sourceLocation: sourceLocation)
            #expect(config.dailyExpenseReminderTimeMinutes == 1260, sourceLocation: sourceLocation)
        }
        let config = fixture.config
        #expect(config.cloudSyncStatus == .running)
        expectDefaults(config)

        config.billReminderDaysBefore = 7
        config.billReminderTimeMinutes = 1125
        config.hideBillReminderDetails = false
        // Turned on one at a time, so swapped keys can't pass.
        config.billRemindersEnabled = true
        #expect(fixture.defaults.bool(forKey: "billRemindersEnabled"))
        #expect(!fixture.defaults.bool(forKey: "dailyExpenseReminderEnabled"))
        config.dailyExpenseReminderEnabled = true
        config.dailyExpenseReminderTimeMinutes = 1260
        #expect(fixture.defaults.integer(forKey: "billReminderDaysBefore") == 7)
        #expect(fixture.defaults.integer(forKey: "billReminderTimeMinutes") == 1125)
        #expect(fixture.defaults.object(forKey: "hideBillReminderDetails") as? Bool == false)
        #expect(fixture.defaults.bool(forKey: "dailyExpenseReminderEnabled"))
        #expect(fixture.defaults.integer(forKey: "dailyExpenseReminderTimeMinutes") == 1260)

        fixture.post(keys: keys)
        await drainNotifications()
        expectEdits(config)
        let reopened = fixture.makeConfiguration()
        expectEdits(reopened)

        reopened.resetAllSettings()
        expectDefaults(reopened)
        #expect(keys.allSatisfy { fixture.defaults.object(forKey: $0) == nil })
        expectDefaults(fixture.makeConfiguration())
        #expect(fixture.cloud.writtenKeys.isEmpty)
        for key in keys {
            #expect(!fixture.cloud.operations.contains(.read(key)))
            #expect(!fixture.cloud.operations.contains(.remove(key)))
        }
    }

    private static let reminderTimes: [(ReferenceWritableKeyPath<AppConfiguration, Int>, key: String, fallback: Int)] = [
        (\.billReminderTimeMinutes, "billReminderTimeMinutes", 540),
        (\.dailyExpenseReminderTimeMinutes, "dailyExpenseReminderTimeMinutes", 1200),
    ]

    @Test(arguments: [0, 1439])
    func reminderTimeBoundariesPersistAndReload(minutes: Int) throws {
        for (time, key, _) in Self.reminderTimes {
            let fixture = try Fixture()
            fixture.config[keyPath: time] = minutes
            #expect(fixture.config[keyPath: time] == minutes)
            #expect(fixture.defaults.object(forKey: key) as? Int == minutes)
            #expect(fixture.makeConfiguration()[keyPath: time] == minutes)
        }
    }

    @Test(arguments: [Int.min, -1, 1440, Int.max])
    func invalidReminderTimesRetainAssignmentsAndFallBackWhenPersisted(minutes: Int) throws {
        for (time, key, fallback) in Self.reminderTimes {
            let fixture = try Fixture()
            let config = fixture.config
            config[keyPath: time] = 1125
            config[keyPath: time] = minutes
            #expect(config[keyPath: time] == 1125)
            #expect(fixture.defaults.integer(forKey: key) == 1125)
            #expect(fixture.makeConfiguration()[keyPath: time] == 1125)

            fixture.defaults.set(minutes, forKey: key)
            #expect(fixture.makeConfiguration()[keyPath: time] == fallback)
        }
    }

    @Test
    func billReminderTimeChangesNotifyObservers() async throws {
        let fixture = try Fixture()
        let config = fixture.config
        await confirmation("Reminder time change is observable") { changed in
            withObservationTracking {
                _ = config.billReminderTimeMinutes
            } onChange: {
                changed()
            }
            config.billReminderTimeMinutes = 1125
        }
    }

    @Test
    func billReminderDaysAcceptOneThroughSevenAndRejectInvalidAssignments() throws {
        let fixture = try Fixture()
        let config = fixture.config
        for days in 1...7 {
            config.billReminderDaysBefore = days
            #expect(config.billReminderDaysBefore == days)
            #expect(fixture.defaults.integer(forKey: "billReminderDaysBefore") == days)
        }

        config.billReminderDaysBefore = 4
        for days in [Int.min, -1, 0, 8, Int.max] {
            config.billReminderDaysBefore = days
            #expect(config.billReminderDaysBefore == 4)
            #expect(fixture.defaults.integer(forKey: "billReminderDaysBefore") == 4)
        }
        #expect(fixture.makeConfiguration().billReminderDaysBefore == 4)
    }

    @Test(arguments: [Int.min, -1, 0, 8, Int.max])
    func invalidPersistedBillReminderDaysFallBackToOne(days: Int) throws {
        let fixture = try Fixture()
        fixture.defaults.set(days, forKey: "billReminderDaysBefore")
        #expect(fixture.makeConfiguration().billReminderDaysBefore == 1)
    }

    @Test
    func startupAndRemoteChangesPersistValidatedValuesWithoutEchoingOldLocalData() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set("Light", forKey: "appearance")
        fixture.defaults.set(1200, forKey: "totalMonthlyIncome")
        fixture.cloud.values = [
            Key.ledgerCurrency.storageKey: "USD", "appearance": "Dark", "totalMonthlyIncome": 7300,
            "needsPercent": 0.6, "wantsPercent": 0.25, "savingsPercent": 0.15,
            "smartTaggingMode": "AI", "hasCompletedSetup": true,
        ]
        let config = fixture.config
        #expect(config.selectedAppearance == .dark)
        #expect(config.totalMonthlyIncome == 7300)
        #expect(config.smartTaggingMode == .ai)
        #expect(config.hasCompletedSetupOnAnotherDevice)
        #expect(config.cloudSyncStatus == .running)
        fixture.expectAllocation(0.6, 0.25, 0.15)
        #expect(fixture.defaults.string(forKey: "appearance") == "Dark")
        #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 7300)
        #expect(fixture.defaults.string(forKey: "smartTaggingMode") == "AI")
        #expect(fixture.cloud.writtenKeys.isEmpty)

        fixture.cloud.operations.removeAll()
        fixture.cloud.values["appearance"] = "Light"
        fixture.cloud.values["totalMonthlyIncome"] = 8400
        fixture.cloud.values["needsPercent"] = 0.45
        fixture.cloud.values["wantsPercent"] = 0.35
        fixture.cloud.values["savingsPercent"] = 0.2
        // A single changed allocation key must pull and apply the complete remote triple.
        fixture.post(keys: ["appearance", "totalMonthlyIncome", "needsPercent"])
        await drainNotifications()
        #expect(config.selectedAppearance == .light)
        #expect(config.totalMonthlyIncome == 8400)
        #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 8400)
        fixture.expectAllocation(0.45, 0.35, 0.2)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        #expect(!fixture.cloud.operations.contains(.synchronize))
    }

    @Test
    func delayedInitialSyncDoesNotUploadFallbackOrOldPreferences() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set("Light", forKey: "appearance")
        fixture.defaults.set(1200, forKey: "totalMonthlyIncome")
        fixture.cloud.synchronizationResult = false
        let config = fixture.config
        #expect(config.cloudSyncStatus == .synchronizationUnavailable)
        #expect(config.ledgerCurrencyCode == "USD")
        #expect(fixture.cloud.writtenKeys.isEmpty)
        fixture.cloud.operations.removeAll()
        fixture.cloud.values = [Key.ledgerCurrency.storageKey: "EUR", "totalMonthlyIncome": 9900, "appearance": "Dark"]
        fixture.post(reason: NSUbiquitousKeyValueStoreInitialSyncChange)
        await drainNotifications()
        #expect(config.selectedAppearance == .dark)
        #expect(config.totalMonthlyIncome == 9900)
        #expect(config.ledgerCurrencyCode == "EUR")
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "EUR")
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func malformedLocalDefaultsFallBackToSafeValues() throws {
        let fixture = try Fixture()
        let invalidIncomes: [Any] = [true, -1, 1.25, Double.nan, Double.infinity, Double.greatestFiniteMagnitude, "500"]
        for income in invalidIncomes {
            fixture.defaults.set(income, forKey: "totalMonthlyIncome")
            fixture.defaults.set("unknown", forKey: "appearance")
            fixture.defaults.set("unknown", forKey: "smartTaggingMode")
            fixture.defaults.set(0.8, forKey: "needsPercent")
            fixture.defaults.set(0.7, forKey: "wantsPercent")
            fixture.defaults.set(0.2, forKey: "savingsPercent")
            let config = fixture.makeConfiguration()
            #expect(config.totalMonthlyIncome == 0)
            #expect(config.selectedAppearance == .system)
            #expect(config.smartTaggingMode == .history)
            fixture.expectAllocation(0.5, 0.3, 0.2)
            #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 0)
        }
    }

    @Test
    func invalidRemoteIncomeAndNonBooleanSetupFlagsAreRejected() throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set(3200, forKey: "totalMonthlyIncome")
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = "USD"
        let config = fixture.config
        let invalidIncomes: [Any] = [true, false, -1, 1.25, Double.nan, Double.infinity, -Double.infinity,
                                    Double.greatestFiniteMagnitude, "500", [500]]
        for income in invalidIncomes {
            fixture.cloud.values["totalMonthlyIncome"] = income
            fixture.cloud.values["appearance"] = "invalid"
            fixture.cloud.values["smartTaggingMode"] = "invalid"
            config.recheckPreferences()
            #expect(config.totalMonthlyIncome == 3200)
            #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 3200)
            #expect(config.selectedAppearance == .system)
            #expect(config.smartTaggingMode == .history)
        }
        for flag in [1, "true", 1.0] as [Any] {
            fixture.cloud.values["hasCompletedSetup"] = flag
            config.recheckPreferences()
            #expect(!config.hasCompletedSetupOnAnotherDevice)
        }
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func invalidOrIncompleteRemoteAllocationsAreRejectedAsAWhole() throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = "USD"
        let config = fixture.config
        let invalidAllocations: [[Any?]] = [
            [0.8, 0.3, 0.2], [-0.1, 0.9, 0.2], [1.1, 0.0, -0.1],
            [Double.nan, 0.3, 0.2], [0.5, Double.infinity, 0.2],
            [true, 0.0, 0.0], [0.5, "0.3", 0.2], [0.6, nil, 0.4],
        ]
        for allocation in invalidAllocations {
            fixture.cloud.values["needsPercent"] = allocation[0]
            fixture.cloud.values["wantsPercent"] = allocation[1]
            fixture.cloud.values["savingsPercent"] = allocation[2]
            config.recheckPreferences()
            fixture.expectAllocation(0.5, 0.3, 0.2)
        }
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func localValidationRejectsInvalidNumbersAndOnlyPublishesCoherentAllocation() throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = "USD"
        let config = fixture.config
        config.totalMonthlyIncome = 3200
        fixture.cloud.operations.removeAll()
        config.totalMonthlyIncome = -1
        for invalid in [Double.nan, .infinity, -.infinity, -0.1, 1.1] {
            #expect(MonthlyBudget.Allocation(needs: invalid, wants: 0.3, savings: 0.2) == nil)
            #expect(MonthlyBudget.Allocation(needs: 0.5, wants: invalid, savings: 0.2) == nil)
            #expect(MonthlyBudget.Allocation(needs: 0.5, wants: 0.3, savings: invalid) == nil)
        }
        config.updateNeeds(.nan)
        config.updateWants(.infinity)
        #expect(config.totalMonthlyIncome == 3200)
        #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 3200)
        fixture.expectAllocation(0.5, 0.3, 0.2)
        #expect(fixture.cloud.operations.isEmpty)

        #expect(MonthlyBudget.Allocation(needs: 0.6, wants: 0.25, savings: 0.2) == nil)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        config.allocation = try #require(.init(needs: 0.6, wants: 0.25, savings: 0.15))
        #expect(Set(fixture.cloud.writtenKeys) == Set(Key.allocation.map(\.storageKey)))
        #expect(fixture.cloud.writtenKeys.count == 3)
        #expect(fixture.cloud.values["needsPercent"] as? Double == 0.6)
        #expect(fixture.cloud.values["wantsPercent"] as? Double == 0.25)
        #expect(fixture.cloud.values["savingsPercent"] as? Double == 0.15)
        fixture.expectAllocation(0.6, 0.25, 0.15)
    }

    @Test(arguments: [nil, "invalid", "EUR"] as [String?])
    func remoteIncomeAndAllocationApplyIndependentlyOfCurrency(remote: String?) throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set(3200, forKey: "totalMonthlyIncome")
        fixture.cloud.values = ["totalMonthlyIncome": 9900, "needsPercent": 0.6, "wantsPercent": 0.2, "savingsPercent": 0.2]
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = remote
        let config = fixture.config
        #expect(config.totalMonthlyIncome == 9900)
        fixture.expectAllocation(0.6, 0.2, 0.2)
        let expectedCurrency = remote == "EUR" ? "EUR" : "USD"
        #expect(config.ledgerCurrencyCode == expectedCurrency)
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == expectedCurrency)
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func wantsThirtyFivePercentReachesAnotherClientAfterPartialDelivery() async throws {
        let phone = try Fixture(supportsCloudSync: true, currency: "USD")
        let tablet = try Fixture(supportsCloudSync: true, currency: "USD")
        let original: [String: Any] = [
            Key.ledgerCurrency.storageKey: "USD",
            "needsPercent": 0.5, "wantsPercent": 0.3, "savingsPercent": 0.2,
        ]
        phone.cloud.values = original
        tablet.cloud.values = original
        let sender = phone.config
        _ = tablet.config
        phone.cloud.operations.removeAll()
        tablet.cloud.operations.removeAll()

        sender.updateWants(0.35)
        phone.expectAllocation(0.5, 0.35, 0.15)
        #expect(Set(phone.cloud.writtenKeys) == Set(Key.allocation.map(\.storageKey)))

        // KVS keys can arrive separately; never apply an inconsistent intermediate budget.
        tablet.cloud.values["wantsPercent"] = phone.cloud.values["wantsPercent"]
        tablet.post(keys: ["wantsPercent"])
        await drainNotifications()
        tablet.expectAllocation(0.5, 0.3, 0.2)
        tablet.cloud.values["savingsPercent"] = phone.cloud.values["savingsPercent"]
        tablet.post(keys: ["savingsPercent"])
        await drainNotifications()
        tablet.expectAllocation(0.5, 0.35, 0.15)
        #expect(tablet.cloud.writtenKeys.isEmpty)

        tablet.cloud.operations.removeAll()
        sender.updateWants(0.4)
        for key in Key.allocation { tablet.cloud.values[key.storageKey] = phone.cloud.values[key.storageKey] }
        tablet.post(keys: Key.allocation.map(\.storageKey))
        await drainNotifications()
        tablet.expectAllocation(0.5, 0.4, 0.1)
        #expect(tablet.cloud.writtenKeys.isEmpty)
    }

    @Test
    func automaticStartupDoesNotUploadLocalCurrencyAndIncomeNeedsNoCurrencyHandshake() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        let config = fixture.config
        #expect(fixture.acquisitions == 1)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        config.totalMonthlyIncome = 1200
        #expect(fixture.cloud.writtenKeys == ["totalMonthlyIncome"])
        #expect(fixture.cloud.values[Key.ledgerCurrency.storageKey] == nil)
        config.ledgerCurrencyCode = "EUR"
        config.totalMonthlyIncome = 2400
        #expect(fixture.cloud.values["totalMonthlyIncome"] as? Int == 2400)
        #expect(fixture.cloud.values[Key.ledgerCurrency.storageKey] as? String == "EUR")
    }

    @Test
    func foregroundRecheckAdoptsRemoteValuesWithoutEcho() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        let config = fixture.config
        fixture.cloud.values = ["appearance": "Dark", "totalMonthlyIncome": 8500,
                                "needsPercent": 0.4, "wantsPercent": 0.3, "savingsPercent": 0.3]
        fixture.cloud.operations.removeAll()
        config.recheckPreferences()
        #expect(config.selectedAppearance == .dark)
        #expect(config.totalMonthlyIncome == 8500)
        fixture.expectAllocation(0.4, 0.3, 0.3)
        #expect(fixture.acquisitions == 1)
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func accountChangeRecoversAutomaticallyWithoutPublishingOldPreferences() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values = ["appearance": "Dark", "hasCompletedSetup": true]
        let config = fixture.config
        fixture.post(reason: NSUbiquitousKeyValueStoreAccountChange)
        fixture.post(keys: ["hasCompletedSetup"])
        await drainNotifications()
        #expect(config.cloudSyncStatus == .accountChanged)
        #expect(!config.hasCompletedSetupOnAnotherDevice)
        fixture.cloud.operations.removeAll()
        config.selectedAppearance = .light
        config.markSetupComplete()
        #expect(fixture.cloud.operations.isEmpty)
        fixture.cloud.values = ["appearance": "Dark", "totalMonthlyIncome": 8000]
        config.recheckPreferences()
        #expect(config.selectedAppearance == .dark)
        #expect(config.totalMonthlyIncome == 8000)
        #expect(config.cloudSyncStatus == .running)
        #expect(fixture.acquisitions == 2)
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func currencyNotificationAdoptsDenominationWithoutReadingOrChangingAmounts() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.defaults.set(3200, forKey: "totalMonthlyIncome")
        fixture.cloud.values = [Key.ledgerCurrency.storageKey: "EUR", "totalMonthlyIncome": 9900,
                                "needsPercent": 0.6, "wantsPercent": 0.2, "savingsPercent": 0.2]
        let config = fixture.config
        #expect(config.ledgerCurrencyCode == "EUR")
        #expect(config.totalMonthlyIncome == 9900)
        fixture.cloud.operations.removeAll()
        fixture.cloud.values["totalMonthlyIncome"] = 1234
        fixture.cloud.values[Key.ledgerCurrency.storageKey] = "USD"
        fixture.post(keys: [Key.ledgerCurrency.storageKey])
        await drainNotifications()
        #expect(config.ledgerCurrencyCode == "USD")
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "USD")
        #expect(config.totalMonthlyIncome == 9900)
        #expect(fixture.defaults.integer(forKey: "totalMonthlyIncome") == 9900)
        fixture.expectAllocation(0.6, 0.2, 0.2)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        #expect(fixture.cloud.operations == [.read(Key.ledgerCurrency.storageKey)])
    }

    @Test
    func currencyReplacementIsObservableAndPreservesIncomeAndBudgets() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        let config = fixture.config
        config.totalMonthlyIncome = 3200
        config.updateNeeds(0.6)
        let budget = config.budget
        fixture.cloud.operations.removeAll()

        await confirmation("Currency change is observable") { changed in
            withObservationTracking {
                _ = config.ledgerCurrencyCode
            } onChange: {
                changed()
            }
            config.ledgerCurrencyCode = "JPY"
        }

        #expect(config.ledgerCurrencyCode == "JPY")
        #expect(config.totalMonthlyIncome == 3200)
        #expect(config.budget == budget)
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "JPY")
        #expect(fixture.cloud.operations == [.write(Key.ledgerCurrency.storageKey)])
        #expect(fixture.makeConfiguration().ledgerCurrencyCode == "JPY")
    }

    @Test(arguments: ["", "usd", "ZZZ", " USD "])
    func invalidCurrencyAssignmentsRetainTheSavedValueAndInvalidDefaultsUseSuggestion(code: String) throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "EUR")
        let config = fixture.config
        fixture.cloud.operations.removeAll()
        config.ledgerCurrencyCode = code
        #expect(config.ledgerCurrencyCode == "EUR")
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "EUR")
        #expect(fixture.cloud.operations.isEmpty)

        fixture.defaults.set(code, forKey: LedgerCurrency.storageKey)
        #expect(fixture.makeConfiguration().ledgerCurrencyCode == LedgerCurrency.suggestedCode())
        #expect(fixture.cloud.writtenKeys.isEmpty)
    }

    @Test
    func invalidOrRemovedRemoteCurrencyRetainsTheLocalDenominationWithoutEcho() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "GBP")
        let config = fixture.config
        let invalidValues: [Any?] = [nil, "", "usd", "ZZZ", " USD ", 123, true, ["EUR"]]
        for value in invalidValues {
            fixture.cloud.values[Key.ledgerCurrency.storageKey] = value
            fixture.cloud.operations.removeAll()
            fixture.post(keys: [Key.ledgerCurrency.storageKey])
            await drainNotifications()
            #expect(config.ledgerCurrencyCode == "GBP")
            #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "GBP")
            #expect(fixture.cloud.operations == [.read(Key.ledgerCurrency.storageKey)])
        }
    }

    @Test
    func startupSuggestionIsPersistedLocallyButNotPublishedUntilEdited() throws {
        let fixture = try Fixture(supportsCloudSync: true)
        let config = fixture.config
        #expect(config.ledgerCurrencyCode == LedgerCurrency.suggestedCode())
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == config.ledgerCurrencyCode)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        config.ledgerCurrencyCode = "GBP"
        #expect(LedgerCurrency.persistedCode(defaults: fixture.defaults) == "GBP")
        #expect(fixture.cloud.writtenKeys == [Key.ledgerCurrency.storageKey])
    }

    @Test
    func resetDeletesCloudPreferencesWithoutStoppingSyncOrPublishingDefaults() async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values = [Key.ledgerCurrency.storageKey: "USD", "appearance": "Dark", "totalMonthlyIncome": 7000]
        let config = fixture.config
        fixture.cloud.operations.removeAll()
        #expect(config.resetAllSettings())
        #expect(Set(fixture.cloud.operations) == Set(Key.allCases.map { .remove($0.storageKey) } + [.synchronize]))
        #expect(fixture.cloud.operations.last == .synchronize)
        #expect(fixture.cloud.writtenKeys.isEmpty)
        #expect(config.cloudSyncStatus == .running)
        #expect(config.ledgerCurrencyCode == LedgerCurrency.suggestedCode())
        #expect(config.totalMonthlyIncome == 0)
        config.recheckPreferences()
        #expect(Key.allCases.allSatisfy { fixture.defaults.object(forKey: $0.storageKey) == nil })
        config.totalMonthlyIncome = 4200
        #expect(fixture.cloud.values["totalMonthlyIncome"] as? Int == 4200)
        #expect(fixture.acquisitions == 1)
    }

    @Test(arguments: [true, false])
    func resetAfterAccountChangeStillRequestsCloudCleanupAndReportsQueueFailure(synchronizationSucceeds: Bool) async throws {
        let fixture = try Fixture(supportsCloudSync: true, currency: "USD")
        fixture.cloud.values = ["appearance": "Dark", "totalMonthlyIncome": 7000]
        let config = fixture.config
        fixture.post(reason: NSUbiquitousKeyValueStoreAccountChange)
        await drainNotifications()
        fixture.cloud.synchronizationResult = synchronizationSucceeds
        fixture.cloud.operations.removeAll()

        #expect(config.resetAllSettings() == synchronizationSucceeds)
        #expect(fixture.acquisitions == 2)
        #expect(Set(fixture.cloud.operations) == Set(Key.allCases.map { .remove($0.storageKey) } + [.synchronize]))
        #expect(fixture.cloud.writtenKeys.isEmpty)
        #expect(config.totalMonthlyIncome == 0)
        #expect(config.selectedAppearance == .system)
        #expect(config.cloudSyncStatus == .accountChanged)
    }

    @MainActor
    private final class Fixture {
        let localSuite = "AppConfigurationTests.local.\(UUID().uuidString)"
        let defaults: UserDefaults
        let cloud = CloudSpy()
        let notifications = NotificationCenter()
        var acquisitions = 0
        let supportsCloudSync: Bool
        lazy var config = makeConfiguration()

        init(supportsCloudSync: Bool = false, currency: String? = nil) throws {
            defaults = try #require(UserDefaults(suiteName: localSuite))
            self.supportsCloudSync = supportsCloudSync
            if let currency { defaults.set(currency, forKey: LedgerCurrency.storageKey) }
        }

        deinit {
            defaults.removePersistentDomain(forName: localSuite)
        }

        func makeConfiguration() -> AppConfiguration {
            AppConfiguration(defaults: defaults, supportsCloudSync: supportsCloudSync, makeCloudStore: { [unowned self] in
                acquisitions += 1
                return cloud
            }, notificationCenter: notifications)
        }

        func post(reason: Int = NSUbiquitousKeyValueStoreServerChange, keys: [String]? = nil) {
            var info: [String: Any] = [NSUbiquitousKeyValueStoreChangeReasonKey: reason]
            info[NSUbiquitousKeyValueStoreChangedKeysKey] = keys
            notifications.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, userInfo: info)
        }

        func expectAllocation(_ needs: Double, _ wants: Double, _ savings: Double, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(abs(config.allocation.needs - needs) < 0.000001, sourceLocation: sourceLocation)
            #expect(abs(config.allocation.wants - wants) < 0.000001, sourceLocation: sourceLocation)
            #expect(abs(config.allocation.savings - savings) < 0.000001, sourceLocation: sourceLocation)
            #expect(abs(defaults.double(forKey: "needsPercent") - needs) < 0.000001, sourceLocation: sourceLocation)
            #expect(abs(defaults.double(forKey: "wantsPercent") - wants) < 0.000001, sourceLocation: sourceLocation)
            #expect(abs(defaults.double(forKey: "savingsPercent") - savings) < 0.000001, sourceLocation: sourceLocation)
        }
    }
}
