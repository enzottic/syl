import CoreFoundation
import SageKit
import SwiftUI
import WidgetKit

@MainActor @Observable
final class AppConfiguration {
    private typealias Key = SagePreferences.SyncedKey

    enum Appearance: String, CaseIterable {
        case system = "System"
        case light = "Light"
        case dark = "Dark"

        var colorScheme: ColorScheme? {
            switch self {
            case .light: .light
            case .dark: .dark
            case .system: nil
            }
        }
    }

    private let defaults: UserDefaults?
    private let preferenceSync: PreferenceSyncService
    let supportsCloudSync: Bool
    private(set) var hasCompletedSetupOnAnotherDevice = false
    private(set) var cloudSyncStatus: PreferenceSyncService.Status = .stopped

    // Only local edits publish to iCloud. Loading, remote updates and reset
    // assign the stored values directly, without triggering another upload.
    private var currency = "USD"
    private var appearance: Appearance = .system
    private var tagging: SmartTaggingMode = .history
    private(set) var budget = MonthlyBudget()

    var ledgerCurrencyCode: String {
        get { currency }
        set {
            guard let code = LedgerCurrency.validatedCode(newValue) else { return }
            currency = code
            publish([.ledgerCurrency: code])
            if defaults != nil { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    var selectedAppearance: Appearance {
        get { appearance }
        set {
            appearance = newValue
            publish([.appearance: newValue.rawValue])
        }
    }

    var smartTaggingMode: SmartTaggingMode {
        get { tagging }
        set {
            tagging = newValue
            publish([.smartTaggingMode: newValue.rawValue])
        }
    }

    var totalMonthlyIncome: Int {
        get { budget.income }
        set {
            guard newValue >= 0 else { return }
            budget.income = newValue
            publish([.totalMonthlyIncome: newValue])
        }
    }

    var allocation: MonthlyBudget.Allocation {
        get { budget.allocation }
        set {
            budget.allocation = newValue
            publish(allocationValues)
            if defaults != nil { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    private var allocationValues: [Key: Any] {
        [.needsPercent: allocation.needs, .wantsPercent: allocation.wants, .savingsPercent: allocation.savings]
    }

    func updateNeeds(_ value: Double) {
        guard value.isFinite else { return }
        let needs = min(max(value, 0), 1)
        setAllocation(needs: needs, wants: adjusted(allocation.wants, remaining: 1 - needs))
    }

    func updateWants(_ value: Double) {
        guard value.isFinite else { return }
        let wants = min(max(value, 0), 1)
        setAllocation(needs: adjusted(allocation.needs, remaining: 1 - wants), wants: wants)
    }

    private func adjusted(_ current: Double, remaining: Double) -> Double {
        current <= remaining ? current : min(round(remaining / 0.05) * 0.05, remaining)
    }

    private func setAllocation(needs: Double, wants: Double) {
        if let split = MonthlyBudget.Allocation(needs: needs, wants: wants, savings: max(1 - needs - wants, 0)) {
            allocation = split
        }
    }

    // MARK: - Device-local settings

    private enum LocalKey: String, CaseIterable {
        case dashboardWidgetOrder, billRemindersEnabled, billReminderDaysBefore, hideBillReminderDetails
        case billReminderTimeMinutes, dailyExpenseReminderEnabled, dailyExpenseReminderTimeMinutes
    }

    var dashboardWidgetOrder = DashboardWidgetID.defaultOrder {
        didSet { defaults?.set(dashboardWidgetOrder.map(\.rawValue), forKey: LocalKey.dashboardWidgetOrder.rawValue) }
    }

    var categoryColors = CategoryColors.default {
        didSet {
            guard let defaults else { return }
            categoryColors.save(to: defaults)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    var expenseColorSource: ExpenseColorSource = .category {
        didSet {
            guard let defaults else { return }
            defaults.set(expenseColorSource.rawValue, forKey: ExpenseColorSource.storageKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    var billRemindersEnabled = false {
        didSet { defaults?.set(billRemindersEnabled, forKey: LocalKey.billRemindersEnabled.rawValue) }
    }

    var hideBillReminderDetails = true {
        didSet { defaults?.set(hideBillReminderDetails, forKey: LocalKey.hideBillReminderDetails.rawValue) }
    }

    var dailyExpenseReminderEnabled = false {
        didSet { defaults?.set(dailyExpenseReminderEnabled, forKey: LocalKey.dailyExpenseReminderEnabled.rawValue) }
    }

    private var billDays = 1
    private var billTime = 540
    private var dailyTime = 1200

    var billReminderDaysBefore: Int {
        get { billDays }
        set {
            guard (1...7).contains(newValue) else { return }
            billDays = newValue
            defaults?.set(newValue, forKey: LocalKey.billReminderDaysBefore.rawValue)
        }
    }

    var billReminderTimeMinutes: Int {
        get { billTime }
        set {
            guard (0..<1440).contains(newValue) else { return }
            billTime = newValue
            defaults?.set(newValue, forKey: LocalKey.billReminderTimeMinutes.rawValue)
        }
    }

    var dailyExpenseReminderTimeMinutes: Int {
        get { dailyTime }
        set {
            guard (0..<1440).contains(newValue) else { return }
            dailyTime = newValue
            defaults?.set(newValue, forKey: LocalKey.dailyExpenseReminderTimeMinutes.rawValue)
        }
    }

    // MARK: - Loading and sync

    convenience init() {
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            self.init(preview: ())
        } else {
            self.init(defaults: SagePreferences.defaults)
        }
    }

    static var preview: AppConfiguration { AppConfiguration(preview: ()) }

    private init(preview: Void) {
        defaults = nil
        supportsCloudSync = SageModelContainer.supportsCloudSync
        preferenceSync = PreferenceSyncService(isEnabled: { false })
        budget.income = 5_000
        tagging = .none
    }

    init(
        defaults: UserDefaults,
        supportsCloudSync: Bool = SageModelContainer.supportsCloudSync,
        makeCloudStore: (() -> any CloudPreferenceStore)? = nil,
        notificationCenter: NotificationCenter = .default
    ) {
        self.defaults = defaults
        self.supportsCloudSync = supportsCloudSync
        preferenceSync = PreferenceSyncService(
            isEnabled: { supportsCloudSync },
            makeStore: makeCloudStore,
            notificationCenter: notificationCenter
        )

        currency = LedgerCurrency.persistedCode(defaults: defaults) ?? LedgerCurrency.suggestedCode()
        appearance = defaults.string(forKey: Key.appearance.storageKey).flatMap(Appearance.init(rawValue:)) ?? .system
        tagging = SmartTaggingMode.stored(in: defaults) ?? .history
        budget = MonthlyBudget(defaults: defaults)
        dashboardWidgetOrder = DashboardWidgetID.resolvedOrder(
            defaults.stringArray(forKey: LocalKey.dashboardWidgetOrder.rawValue) ?? []
        )
        categoryColors = CategoryColors.load(from: defaults)
        _expenseColorSource = ExpenseColorSource.load(from: defaults)
        _billRemindersEnabled = defaults.bool(forKey: LocalKey.billRemindersEnabled.rawValue)
        _hideBillReminderDetails = defaults.object(forKey: LocalKey.hideBillReminderDetails.rawValue) as? Bool ?? true
        _dailyExpenseReminderEnabled = defaults.bool(forKey: LocalKey.dailyExpenseReminderEnabled.rawValue)

        func stored(_ key: LocalKey, in range: Range<Int>, fallback: Int) -> Int {
            guard let value = defaults.object(forKey: key.rawValue) as? Int, range.contains(value) else { return fallback }
            return value
        }
        billDays = stored(.billReminderDaysBefore, in: 1..<8, fallback: billDays)
        billTime = stored(.billReminderTimeMinutes, in: 0..<1440, fallback: billTime)
        dailyTime = stored(.dailyExpenseReminderTimeMinutes, in: 0..<1440, fallback: dailyTime)
        saveLocally([.ledgerCurrency: currency, .appearance: appearance.rawValue,
                     .smartTaggingMode: tagging.rawValue, .totalMonthlyIncome: budget.income])
        saveLocally(allocationValues)

        preferenceSync.onChange = { [weak self] in self?.applyRemote($0) }
        preferenceSync.onStatusChange = { [weak self] status in
            if status == .accountChanged { self?.hasCompletedSetupOnAnotherDevice = false }
            self?.cloudSyncStatus = status
        }
        preferenceSync.start()
    }

    private func publish(_ values: [Key: Any]) {
        saveLocally(values)
        preferenceSync.publish(values)
    }

    private func saveLocally(_ values: [Key: Any]) {
        guard let defaults else { return }
        for (key, value) in values { defaults.set(value, forKey: key.storageKey) }
    }

    private func applyRemote(_ snapshot: PreferenceSyncService.Snapshot) {
        if let code = LedgerCurrency.validatedCode(snapshot[.ledgerCurrency] as? String), code != currency {
            currency = code
            saveLocally([.ledgerCurrency: code])
        }
        if let raw = snapshot[.appearance] as? String, let value = Appearance(rawValue: raw), value != appearance {
            appearance = value
            saveLocally([.appearance: raw])
        }
        if let raw = snapshot[.smartTaggingMode] as? String, let mode = SmartTaggingMode(rawValue: raw), mode != tagging {
            tagging = mode
            saveLocally([.smartTaggingMode: raw])
        }
        if snapshot.keys.contains(.hasCompletedSetup) {
            let value = snapshot[.hasCompletedSetup] as? NSNumber
            hasCompletedSetupOnAnotherDevice = value.map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false
        }
        var updated = budget
        updated.apply { snapshot[$0] }
        if updated.income != budget.income {
            budget.income = updated.income
            saveLocally([.totalMonthlyIncome: budget.income])
        }
        if updated.allocation != budget.allocation {
            budget.allocation = updated.allocation
            saveLocally(allocationValues)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func recheckPreferences() { preferenceSync.recheck() }
    func markSetupComplete() { preferenceSync.markSetupComplete() }

    func resetRemoteSetup() {
        preferenceSync.publish([.hasCompletedSetup: false])
        hasCompletedSetupOnAnotherDevice = false
    }

    @discardableResult
    func resetAllSettings() -> Bool {
        let queued = preferenceSync.reset()
        currency = defaults == nil ? "USD" : LedgerCurrency.suggestedCode()
        appearance = .system
        budget = MonthlyBudget()
        tagging = .history
        hasCompletedSetupOnAnotherDevice = false
        categoryColors = .default
        expenseColorSource = .category
        dashboardWidgetOrder = DashboardWidgetID.defaultOrder
        billRemindersEnabled = false
        hideBillReminderDetails = true
        dailyExpenseReminderEnabled = false
        billDays = 1
        billTime = 540
        dailyTime = 1200

        guard let defaults else { return queued }
        LedgerCurrency.reset(defaults: defaults)
        CategoryColors.reset(in: defaults)
        defaults.removeObject(forKey: ExpenseColorSource.storageKey)
        for key in Key.allCases where key != .ledgerCurrency { defaults.removeObject(forKey: key.storageKey) }
        for key in LocalKey.allCases where key != .dashboardWidgetOrder { defaults.removeObject(forKey: key.rawValue) }
        WidgetCenter.shared.reloadAllTimelines()
        return queued
    }
}
